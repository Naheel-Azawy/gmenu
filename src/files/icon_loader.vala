using Gtk;

// One pending icon for one Gtk.Image. The image is held through a
// WeakRef, not a strong reference: an item that gets deleted or replaced
// (id-based replace, cmd=delete) while its icon is still queued must be
// free to finalize, and the loader must notice that and skip the work.
// A texture that is `scale' times denser than its logical size, so an icon
// decoded for a HiDPI screen is as big as one decoded for a normal one,
// only sharper.
class ScaledTexture : Object, Gdk.Paintable {
	private Gdk.Texture tex;
	private int w;
	private int h;

	// `size' is the logical size the icon is meant to have: its longer
	// side. The texture may be denser (HiDPI) or, for a file that does not
	// scale up, smaller; either way the icon is shown at `size'.
	public ScaledTexture(Gdk.Texture tex, int size) {
		this.tex = tex;
		int longer = int.max(1, int.max(tex.width, tex.height));
		this.w = int.max(1, (size * tex.width  + longer / 2) / longer);
		this.h = int.max(1, (size * tex.height + longer / 2) / longer);
	}

	public void snapshot(Gdk.Snapshot snapshot, double width, double height) {
		this.tex.snapshot(snapshot, width, height);
	}

	public int get_intrinsic_width() {
		return this.w;
	}

	public int get_intrinsic_height() {
		return this.h;
	}

	public double get_intrinsic_aspect_ratio() {
		return (double) this.w / this.h;
	}

	public Gdk.PaintableFlags get_flags() {
		return Gdk.PaintableFlags.STATIC_SIZE | Gdk.PaintableFlags.STATIC_CONTENTS;
	}
}

// A decoded icon that came out smaller than asked for (newer image
// loaders do not scale up) is scaled up to the size, keeping its aspect.
Gdk.Pixbuf fit_up(Gdk.Pixbuf pb, int px) {
	int longer = int.max(pb.width, pb.height);
	if (longer >= px || longer <= 0) return pb;
	int w = int.max(1, (px * pb.width  + longer / 2) / longer);
	int h = int.max(1, (px * pb.height + longer / 2) / longer);
	return pb.scale_simple(w, h, Gdk.InterpType.BILINEAR) ?? pb;
}

// The densest monitor: images are not realized when their icon is asked
// for, so the widget cannot say what scale it will be shown at.
int display_scale() {
	int best = 1;
	var monitors = Gdk.Display.get_default().get_monitors();
	for (uint i = 0; i < monitors.get_n_items(); i++) {
		best = int.max(best, ((Gdk.Monitor) monitors.get_item(i)).scale_factor);
	}
	return best;
}

class IconRequest {
	public WeakRef image_ref;
	public string  icon; // theme icon name (extension already stripped) or an absolute path
	public int     size; // logical pixels
	public int     scale = 1;
	public string  key   = "";
	// recycled rows (ModelList): a request is stale once its image has
	// been bound to another item; 0 = not tracked
	public uint gen   = 0;
	public bool thumb = false; // an image file is its own icon
	// File-type icons: `file' is the path whose type decides the icon. It
	// is resolved to theme icon names off the main thread, then the
	// request carries on as an ordinary theme icon (`icon' = the names).
	public string? file    = null;
	public bool    is_file = false; // no fallback icon if nothing resolves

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
	public string       key;
	public string       path;
	public int          px;             // pixels to decode
	public int          size    = 0;    // logical size it is shown at
	public IconRequest? resolve = null; // set: query the file's type, don't decode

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
	private const int   MAX_ACTIVE   = 8;    // concurrent off-thread decodes
	private const int   FILE_THREADS = 4;
	private const int64 SLICE_US     = 4000; // main-thread time per idle slice
	private const uint  REPRIO_MS    = 60;

	// What visible-first ordering measures against; set by ModelList.
	public Gtk.Widget?     content = null;
	public Gtk.Adjustment? vadj    = null;

	private Gee.LinkedList<IconRequest> queue =
		new Gee.LinkedList<IconRequest>();
	// The finished paintables, shared by every image that shows the same
	// icon at the same size: one texture per icon, not one per row.
	private Gee.HashMap<string, Gdk.Paintable?> cache =
		new Gee.HashMap<string, Gdk.Paintable?>();
	private Gee.HashMap<string, Gee.ArrayList<IconRequest>> waiting =
		new Gee.HashMap<string, Gee.ArrayList<IconRequest>>();

	private Gtk.IconTheme?           theme        = null;
	private ThreadPool<IconFileJob>? pool         = null;
	private int                      active       = 0;
	private bool                     tick_pending = false;
	private uint                     reprio_id    = 0;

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
		img.set_from_icon_name(name);
		img.set_pixel_size(r.size);
	}

	// Registers `img' (an empty Gtk.Image already given its size) to
	// receive `icon' at `size' logical pixels. `urgent' (toolbar icons)
	// jumps the queue.
	public static uint image_gen(Gtk.Image img) {
		return (uint) (size_t) img.get_data<void*>("gen");
	}

	public static uint bump_gen(Gtk.Image img) {
		uint g = image_gen(img) + 1;
		img.set_data<void*>("gen", (void*) (size_t) g);
		return g;
	}

	public void request(Gtk.Image img, string icon, int size, bool urgent = false, uint gen = 0) {
		if (size <= 0) return;
		var r = new IconRequest(img, normalize(icon), size);
		r.gen = gen;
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

	// Like request(), for the icon of the file at `path' (its content
	// type, as a file manager would show it: folder, image, text...).
	public void request_file(Gtk.Image img, string path, int size, uint gen = 0, bool thumb = false) {
		if (size <= 0 || path == "") return;
		var r = new IconRequest(img, "", size);

		r.gen     = gen;
		r.thumb   = thumb;
		r.file    = path;
		r.is_file = true;
		this.queue.offer_tail(r);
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
			// all done: what the decoders used goes back to the system
			if (this.queue.is_empty && this.active == 0) memory_trim_soon();
			return false;
		}
		return true;
	}

	private void start(IconRequest r) {
		var img = r.image();
		if (img == null) return; // item already gone
		if (r.gen != 0 && image_gen(img) != r.gen) return; // row rebound

		r.scale = int.max(img.get_scale_factor(), display_scale());

		if (r.file != null) {
			this.resolve_file(r);
			return;
		}
		r.key = "%s@%d@%d".printf(r.icon, r.size, r.scale);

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
			this.theme = Gtk.IconTheme.get_for_display(Gdk.Display.get_default());
			this.theme.changed.connect(() => this.cache.clear());
		}

		// the first name the theme has; a missing name shows nothing, so
		// the caller's own fallback applies
		string? name = null;
		foreach (var n in r.icon.split(",")) {
			if (this.theme.has_icon(n)) {
				name = n;
				break;
			}
		}
		if (name == null || name.has_suffix("-symbolic")) {
			this.finish(r.key, null);
			return;
		}
		var paintable = this.theme.lookup_icon(name, null, r.size, r.scale,
			Gtk.TextDirection.NONE, (Gtk.IconLookupFlags) 0);
		var file = paintable.file;
		if (file == null || file.get_path() == null) {
			this.finish(r.key, null);
			return;
		}
		// decoding runs off the main thread, as for a file icon
		this.load_file_path(r, file.get_path());
	}

	private void load_file(IconRequest r) {
		this.load_file_path(r, r.icon);
	}

	private void load_file_path(IconRequest r, string path) {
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
			var job = new IconFileJob(r.key, path, r.size * r.scale);
			job.size = r.size;
			this.pool.add(job);
		} catch (ThreadError e) {
			this.active--;
			this.finish(r.key, null);
		}
	}

	private void ensure_pool() {
		if (this.pool != null) return;
		try {
			this.pool = new ThreadPool<IconFileJob>.with_owned_data(
				this.file_worker, FILE_THREADS, false);
		} catch (ThreadError e) {
			this.pool = null;
		}
	}

	// Thumbnails, one per image file and size. Unlike theme icons they grow
	// with every folder shown, so the oldest go first past THUMBS_MAX.
	private const int THUMBS_MAX = 800;
	private Gee.HashMap<string, Gdk.Paintable> thumb_cache = new Gee.HashMap<string, Gdk.Paintable>();
	private Gee.LinkedList<string> thumb_order = new Gee.LinkedList<string>();

	private void thumb_put(string key, Gdk.Paintable p) {
		if (!this.thumb_cache.has_key(key)) {
			this.thumb_order.offer_tail(key);
			while (this.thumb_order.size > THUMBS_MAX) {
				this.thumb_cache.unset(this.thumb_order.poll_head());
			}
		}
		this.thumb_cache[key] = p;
	}

	private static Gdk.Paintable? paintable_for(Gdk.Pixbuf? pb, int size) {
		return pb == null ? null : new ScaledTexture(texture_from_pixbuf(pb), size);
	}

	private void resolve_file(IconRequest r) {
		if (r.thumb) {
			string tkey = r.file + "|" + r.size.to_string();
			if (this.thumb_cache.has_key(tkey)) {
				var img = r.image();
				if (img != null) this.apply(r, img, this.thumb_cache[tkey]);
				return;
			}
		}
		this.ensure_pool();
		if (this.pool == null) return;
		var job = new IconFileJob("", r.file, 0);
		job.resolve = r;
		this.active++;
		try {
			this.pool.add(job);
		} catch (ThreadError e) {
			this.active--;
		}
	}

	// Worker side of resolve_file(): the type's theme icon names, as
	// GIO derives them from the file's content type (stat + sniffing)
	private static string file_icon_names(string path) {
		try {
			var info = File.new_for_path(path).query_info(
				"standard::icon", FileQueryInfoFlags.NONE);
			var ticon = info.get_icon() as ThemedIcon;
			if (ticon != null) {
				return string.joinv(",", ticon.get_names());
			}
		} catch (Error e) {
		}
		return "";
	}

	// Worker-thread side: decode only, touch nothing GTK-owned.
	private void file_worker(owned IconFileJob job) {
		if (job.resolve != null) {
			var req = job.resolve;
			if (req.thumb) {
				// an image is its own icon: decode it, scaled, off the main thread
				Gdk.Pixbuf? tb = null;
				try {
					var fi = File.new_for_path(job.path).query_info(
						"standard::content-type,standard::size", FileQueryInfoFlags.NONE);
					string ct = fi.get_content_type() ?? "";
					int px = req.size * req.scale;
					if (ct.has_prefix("image/") && fi.get_size() < 40 * 1024 * 1024) {
						tb = fit_up(new Gdk.Pixbuf.from_file_at_size(job.path, px, px), px);
					} else if (ct.has_prefix("video/") || ct == "application/pdf") {
						var mt = fi.get_modification_date_time();
						var ext = mt == null ? null : ExternalThumb.get(job.path, ct, mt.to_unix(), px);
						if (ext != null) tb = fit_up(ext, px);
					}
				} catch (Error e) {
					tb = null;
				}
				if (tb != null) {
					string tkey = job.path + "|" + req.size.to_string();
					GLib.Idle.add(() => {
						this.active--;
						var tp = paintable_for(tb, req.size);
						this.thumb_put(tkey, tp);
						var img = req.image();
						if (img != null) this.apply(req, img, tp);
						this.schedule();
						return false;
					});
					return;
				}
			}
			string names = file_icon_names(job.path);
			GLib.Idle.add(() => {
				this.active--;
				req.file = null;
				req.icon = names;
				if (names == "") {
					var img = req.image();
					if (img != null) this.apply(req, img, null);
				} else {
					this.queue.offer_head(req); // goes through cache/dedupe like any theme icon
				}
				this.schedule();
				return false;
			});
			return;
		}
		Gdk.Pixbuf? pb = null;
		try {
			pb = fit_up(new Gdk.Pixbuf.from_file_at_size(job.path, job.px, job.px), job.px);
		} catch (Error e) {
			pb = null;
		}
		string key = job.key;
		int size = job.size;
		GLib.Idle.add(() => {
			this.active--;
			this.finish(key, paintable_for(pb, size));
			this.schedule();
			return false;
		});
	}

	private void finish(string key, Gdk.Paintable? pb) {
		this.cache[key] = pb;
		if (!this.waiting.has_key(key)) return;
		var list = this.waiting[key];
		this.waiting.unset(key);
		foreach (var r in list) {
			var img = r.image();
			if (img != null) this.apply(r, img, pb);
		}
	}

	private void apply(IconRequest r, Gtk.Image img, Gdk.Paintable? pb) {
		if (r.gen != 0 && image_gen(img) != r.gen) return;
		if (pb == null) {
			if (!r.is_file) gtk_fallback(r, img);
		} else {
			img.set_from_paintable(pb);
			img.pixel_size = r.size;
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
		var child = img.get_ancestor(typeof(RowWidget));
		if (child == null) return true; // not in the list (toolbar): always wanted
		Graphene.Point p;
		if (!img.compute_point(this.content, Graphene.Point.zero(), out p)) {
			return false;
		}
		return p.y + r.size >= top && p.y <= bottom;
	}
}
