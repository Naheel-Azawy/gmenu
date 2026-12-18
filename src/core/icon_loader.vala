using Gtk;

// One pending icon for one Gtk.Image. The image is held through a
// WeakRef, not a strong reference: an item that gets deleted or replaced
// (id-based replace, cmd=delete) while its icon is still queued must be
// free to finalize, and the loader must notice that and skip the work.
class IconRequest {
	public WeakRef image_ref;
	public string  icon;  // theme icon name (extension already stripped) or an absolute path
	public int     size;  // logical pixels
	public int     scale = 1;
	public string  key   = "";

	public IconRequest(Gtk.Image image, string icon, int size) {
		this.image_ref = WeakRef(image);
		this.icon      = icon;
		this.size      = size;
	}

	public Gtk.Image? image() {
		return this.image_ref.get() as Gtk.Image;
	}
}

class IconFileJob {
	public string key;
	public string path;
	public int    px;

	public IconFileJob(string key, string path, int px) {
		this.key  = key;
		this.path = path;
		this.px   = px;
	}
}

// Loads item icons without blocking the main loop.
//
// Item.box() used to build every icon synchronously, on the main thread,
// while the item was being pushed: an absolute-path icon was decoded
// right there with Gdk.Pixbuf.from_file_at_size(), and a theme icon was
// looked up and decoded (SVG rasterisation included) on the first draw.
// With a few hundred desktop entries that is what made startup crawl.
//
// Now Item.box() only creates an empty, fixed-size Gtk.Image (so the
// layout is final immediately and doesn't shift when icons arrive) and
// registers a request here. Requests are then handled like this:
//
//  - Lookups (cheap, and the icon theme isn't thread-safe) run on the
//    main thread, but in short time-boxed slices from an idle callback
//    that is lower priority than redraws and input, so the window stays
//    responsive no matter how many icons are queued.
//  - Decoding, the expensive part, runs off the main thread: theme icons
//    through GtkIconInfo.load_icon_async(), absolute-path icons through a
//    small thread pool. The result is applied back on the main thread.
//  - Identical (icon, size, scale) requests share one load and one
//    cached pixbuf; failures are cached too.
//  - Requests that are on screen are served first (see reprioritize()),
//    the rest follow in item order.
class IconLoader {
	private const int   MAX_ACTIVE = 8;     // concurrent off-thread decodes
	private const int   FILE_THREADS = 4;
	private const int64 SLICE_US   = 4000;  // main-thread time per idle slice
	private const uint  REPRIO_MS  = 60;

	// What visible-first ordering measures against; set by ItemsContainer.
	public Gtk.Widget?     content = null;
	public Gtk.Adjustment? vadj    = null;

	private Gee.LinkedList<IconRequest> queue =
		new Gee.LinkedList<IconRequest>();
	private Gee.HashMap<string, Gdk.Pixbuf?> cache =
		new Gee.HashMap<string, Gdk.Pixbuf?>();
	private Gee.HashMap<string, Gee.ArrayList<IconRequest>> waiting =
		new Gee.HashMap<string, Gee.ArrayList<IconRequest>>();

	private Gtk.IconTheme?          theme = null;
	private ThreadPool<IconFileJob>? pool = null;
	private int  active       = 0;
	private bool tick_pending = false;
	private uint reprio_id    = 0;

	// "foo.svg" / "foo.png" -> "foo". The old code did icon.split(".")[0],
	// which also truncated a dotted name such as "org.gnome.Foo.svg" to "org".
	private static string normalize(string icon) {
		if (icon.has_prefix("/")) return icon;
		if (icon.has_suffix(".svg") || icon.has_suffix(".png")) {
			return icon.substring(0, icon.length - 4);
		}
		return icon;
	}

	// What GTK itself would do with the name: used for the empty name,
	// for a name the theme doesn't have (GTK then shows its "missing"
	// icon) and for symbolic icons (which GTK recolours to the theme's
	// foreground color, something a plain pixbuf load wouldn't do).
	private static void gtk_fallback(IconRequest r, Gtk.Image img) {
		string name = r.icon.has_prefix("/") ? "application-x-executable" : r.icon;
		img.set_from_icon_name(name, Gtk.IconSize.MENU);
		img.set_pixel_size(r.size);
	}

	// Registers `img' (an empty Gtk.Image already given its size) to
	// receive `icon' at `size' logical pixels. `urgent' (toolbar icons)
	// jumps the queue.
	public void request(Gtk.Image img, string icon, int size, bool urgent = false) {
		if (size <= 0) return;
		var r = new IconRequest(img, normalize(icon), size);
		if (r.icon == "") {
			gtk_fallback(r, img);
			return;
		}
		if (urgent) {
			this.queue.offer_head(r);
		} else {
			this.queue.offer_tail(r);
		}
		this.schedule();
	}

	private void schedule() {
		if (this.tick_pending) return;
		this.tick_pending = true;
		GLib.Idle.add(this.tick, GLib.Priority.DEFAULT_IDLE);
	}

	private bool tick() {
		int64 deadline = GLib.get_monotonic_time() + SLICE_US;
		while (this.active < MAX_ACTIVE && !this.queue.is_empty) {
			this.start(this.queue.poll_head());
			if (GLib.get_monotonic_time() >= deadline) break;
		}
		if (this.queue.is_empty || this.active >= MAX_ACTIVE) {
			// Out of work, or waiting for a decode to finish: a
			// completion calls schedule() again.
			this.tick_pending = false;
			return false;
		}
		return true;
	}

	private void start(IconRequest r) {
		var img = r.image();
		if (img == null) return; // item already gone

		r.scale = img.get_scale_factor();
		r.key   = "%s@%d@%d".printf(r.icon, r.size, r.scale);

		if (this.cache.has_key(r.key)) {
			this.apply(r, img, this.cache[r.key]);
			return;
		}
		if (this.waiting.has_key(r.key)) {
			this.waiting[r.key].add(r); // identical load already in flight
			return;
		}

		var list = new Gee.ArrayList<IconRequest>();
		list.add(r);
		this.waiting[r.key] = list;

		if (r.icon.has_prefix("/")) {
			this.load_file(r);
		} else {
			this.load_theme(r);
		}
	}

	private void load_theme(IconRequest r) {
		if (this.theme == null) {
			this.theme = Gtk.IconTheme.get_default();
			this.theme.changed.connect(() => this.cache.clear());
		}

		// The same flags a Gtk.Image with a pixel size uses itself
		var info = this.theme.lookup_icon_for_scale(
			r.icon, r.size, r.scale,
			Gtk.IconLookupFlags.USE_BUILTIN | Gtk.IconLookupFlags.FORCE_SIZE);
		if (info == null || info.is_symbolic()) {
			this.finish(r.key, null);
			return;
		}

		this.active++;
		string key = r.key;
		info.load_icon_async.begin(null, (obj, res) => {
			Gdk.Pixbuf? pb = null;
			try {
				pb = info.load_icon_async.end(res);
			} catch (Error e) {
				pb = null;
			}
			this.active--;
			this.finish(key, pb);
			this.schedule();
		});
	}

	private void load_file(IconRequest r) {
		if (this.pool == null) {
			try {
				this.pool = new ThreadPool<IconFileJob>.with_owned_data(
					this.file_worker, FILE_THREADS, false);
			} catch (ThreadError e) {
				this.finish(r.key, null);
				return;
			}
		}
		this.active++;
		try {
			this.pool.add(new IconFileJob(r.key, r.icon, r.size * r.scale));
		} catch (ThreadError e) {
			this.active--;
			this.finish(r.key, null);
		}
	}

	// Worker-thread side: decode only, touch nothing GTK-owned.
	private void file_worker(owned IconFileJob job) {
		Gdk.Pixbuf? pb = null;
		try {
			pb = new Gdk.Pixbuf.from_file_at_size(job.path, job.px, job.px);
		} catch (Error e) {
			pb = null;
		}
		string key = job.key;
		GLib.Idle.add(() => {
			this.active--;
			this.finish(key, pb);
			this.schedule();
			return false;
		});
	}

	private void finish(string key, Gdk.Pixbuf? pb) {
		this.cache[key] = pb;
		if (!this.waiting.has_key(key)) return;
		var list = this.waiting[key];
		this.waiting.unset(key);
		foreach (var r in list) {
			var img = r.image();
			if (img != null) this.apply(r, img, pb);
		}
	}

	private void apply(IconRequest r, Gtk.Image img, Gdk.Pixbuf? pb) {
		if (pb == null) {
			gtk_fallback(r, img);
		} else if (r.scale > 1) {
			img.set_from_surface(Gdk.cairo_surface_create_from_pixbuf(
				pb, r.scale, img.get_window()));
		} else {
			img.set_from_pixbuf(pb);
		}
	}

	// --- visible-first ordering ---------------------------------------

	// Called when the list scrolls or the search filter changes: the
	// pending requests are re-sorted so that icons on (or near) the
	// screen load before the rest. Debounced, so it also runs after GTK
	// has had the chance to lay out what changed.
	public void reprioritize() {
		if (this.reprio_id != 0 || this.queue.size < 2) return;
		this.reprio_id = GLib.Timeout.add(REPRIO_MS, () => {
			this.reprio_id = 0;
			this.reprioritize_now();
			return false;
		});
	}

	private void reprioritize_now() {
		if (this.content == null || this.vadj == null || this.queue.size < 2) {
			return;
		}
		double page   = this.vadj.get_page_size();
		double top    = this.vadj.get_value() - page / 2;
		double bottom = this.vadj.get_value() + page + page / 2;

		var first = new Gee.LinkedList<IconRequest>();
		var rest  = new Gee.LinkedList<IconRequest>();
		foreach (var r in this.queue) {
			if (this.in_view(r, top, bottom)) {
				first.offer_tail(r);
			} else {
				rest.offer_tail(r);
			}
		}
		first.add_all(rest);
		this.queue = first;
	}

	private bool in_view(IconRequest r, double top, double bottom) {
		var img = r.image();
		if (img == null) return false;
		var child = img.get_ancestor(typeof(Gtk.FlowBoxChild));
		if (child == null) return true; // not in the list (toolbar): always wanted
		if (!ItemsContainer.child_shown(child)) return false; // filtered out
		int x, y;
		if (!img.translate_coordinates(this.content, 0, 0, out x, out y)) {
			return false;
		}
		return y + r.size >= top && y <= bottom;
	}
}
