using Gtk;
using Gdk;
using GLib;
using Pango;
using Gee;

// return true to stop delegating
delegate bool OnLaunch(Item item);

class GMenuWin : Gtk.Window {
	public Opts opts = new Opts();

	public OnLaunch        onlaunch     = null;
	public Item[]          items        = null;
	public ItemsContainer  items_cont   = null;
	public Gtk.SearchEntry search_entry = null;

	// used to avoid selection in initial hover
	public int cursor_x = -1;
	public int cursor_y = -1;

	public int ret = 0;

	// Loads this window's item icons in the background; see icon_loader.vala
	public IconLoader icons = new IconLoader();

	// Everything that touches the widgets (adding, replacing and deleting
	// items, building the window, applying a live option...) is requested
	// from the stdin-reading thread, but must run on the main thread.
	// Each request used to become its own Idle source, and push() then
	// spun a nested main loop after every item to keep the window alive
	// -- slow, and recursive, since each nested loop dispatched the next
	// pending push, which spun its own. Requests now go into one queue
	// (run_ui()), in order, which one idle callback (drain_ops()) works
	// through in short, time-boxed slices, yielding to redraws and input
	// in between. The slice length is the only thing the responsiveness of
	// the window during a large load depends on.
	private class WinOp {
		public SourceFunc fn;
		public WinOp(owned SourceFunc f) {
			this.fn = (owned) f;
		}
	}
	private const int64 SLICE_US = 8000;
	private Mutex          ops_mx        = Mutex();
	private GLib.Queue<WinOp> ops         = new GLib.Queue<WinOp>();
	private bool           drain_pending = false;
	private bool           loading_dirty = false;
	private bool           index_scroll_pending = false;

	// Maps a non-empty Item.id to its position in `items', so push_real()
	// can tell a later item with the same id apart from a genuinely new
	// one and replace in place instead of appending.
	private Gee.HashMap<string, int> id_index = new Gee.HashMap<string, int>();

	// where=toolbar items live here instead, next to the search box --
	// see push_toolbar_item()/rebuild_toolbar(). Not flowbox children,
	// so they're outside `items'/id_index entirely (child2item() relies
	// on flowbox child index lining up with `items', which doesn't apply
	// here) and get their own small, parallel handling: toolbar_items is
	// the ordered source of truth (push order; replace-by-id swaps an
	// entry in place, delete removes one), rebuilt into up to
	// opts.maxtoolbar visible buttons plus, if there are more than that,
	// one "More" button whose menu holds the rest -- see
	// rebuild_toolbar(). toolbar_packed is just the currently-displayed
	// widgets, so rebuild_toolbar() can remove exactly those (and
	// nothing else -- prompt/search/done also live in toolbar_row)
	// before repacking. Nothing here keeps the Items themselves alive
	// except toolbar_items: a content item has `items' for that, a
	// toolbar item has no equivalent, and a dangling one segfaulted when
	// its button was actually clicked (confirmed with gdb).
	private Gtk.Box? toolbar_row = null;
	private Gee.ArrayList<Item>       toolbar_items  = new Gee.ArrayList<Item>();
	private Gee.ArrayList<Gtk.Widget> toolbar_packed = new Gee.ArrayList<Gtk.Widget>();

	// Tracks the currently-applied CSS provider so a later live update
	// (see load_css()) can remove it before adding its replacement,
	// instead of stacking providers indefinitely.
	private Gtk.CssProvider? _css_provider = null;

	public void build() {
		this.run_ui(() => {
			this.build_real();
			return false;
		});
	}

	// Runs `fn' on the main thread, in order with everything else passed
	// to run_ui() -- immediately, inline, with --sync (no main loop is
	// running yet then, and everything is already in order).
	private void run_ui(owned SourceFunc fn) {
		if (this.opts.sync) {
			fn();
			return;
		}
		bool kick = false;
		this.ops_mx.lock();
		this.ops.push_tail(new WinOp((owned) fn));
		if (!this.drain_pending) {
			this.drain_pending = true;
			kick = true;
		}
		this.ops_mx.unlock();
		if (kick) {
			GLib.Idle.add(this.drain_ops);
		}
	}

	private bool drain_ops() {
		int64 deadline = GLib.get_monotonic_time() + SLICE_US;
		while (!main_ended) {
			WinOp? op;
			this.ops_mx.lock();
			op = this.ops.pop_head();
			if (op == null) {
				this.drain_pending = false;
			}
			this.ops_mx.unlock();

			if (op == null) {
				this.drain_done();
				return false;
			}
			op.fn();
			if (GLib.get_monotonic_time() >= deadline) {
				this.drain_done();
				return true; // more may be queued; come back after redraws
			}
		}
		return false;
	}

	// Once per slice, instead of once per item
	private void drain_done() {
		if (this.loading_dirty) {
			this.loading_dirty = false;
			this.loading_update();
		}

		// scroll into initially selected item, if any. Deferred a little:
		// the item only has an allocation once GTK has laid it out.
		if (this.opts.index >= 0 &&
			this.items.length > this.opts.index &&
			!this.index_scroll_pending) {
			this.index_scroll_pending = true;
			GLib.Timeout.add(40, () => {
				this.index_scroll_pending = false;
				FlowBoxChild child = this.items_cont.selected_child();
				if (child != null) {
					this.items_cont.smooth_scroll_to(child);
				}
				return false;
			});
		}
	}

	// Loads CSS from opts.css (file or inline string) on top of the
	// built-in CSS. Called at build time and, for a live change, again
	// afterward -- removes the previous provider first so repeated calls
	// don't stack.
	private void load_css() {
		string css_sum = CSS;
		if (this.opts.css != null && this.opts.css.length > 0) {
			var f = File.new_for_path(this.opts.css);
			if (f.query_exists()) {
				try {
					string css_file_out;
					FileUtils.get_contents(this.opts.css, out css_file_out);
					css_sum += "\n" + css_file_out;
				} catch (GLib.FileError ignored) {
				}
			} else {
				css_sum += "\n" + this.opts.css;
			}
		}
		var screen = this.get_screen();
		if (this._css_provider != null) {
			Gtk.StyleContext.remove_provider_for_screen(screen, this._css_provider);
		}
		var provider = new Gtk.CssProvider();
		try {
			provider.load_from_data(css_sum, css_sum.length);
			Gtk.StyleContext.add_provider_for_screen(
				screen, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
			this._css_provider = provider;
		} catch (Error e) {
			stderr.printf("Failed loading CSS\n");
		}
	}

	// Resolves opts.dims (defaulting it first, if still unset) against
	// the current monitor geometry and applies it. Called at build time
	// (before the window is realized, so set_default_size()) and, for a
	// live change, again afterward (so resize() instead, which is what
	// actually moves an already-shown window).
	private void apply_dims() {
		Gdk.Rectangle geo = this.geometry();
		if (this.opts.dims == null) {
			if (geo.width >= geo.height) {
				this.opts.dims = "45%x80%";
			} else {
				this.opts.dims = "55%x50%";
			}
		}
		int[] res_dim = this.parse_dims(this.opts.dims, geo.width, geo.height);
		if (this.get_realized()) {
			this.resize(res_dim[0], res_dim[1]);
		} else {
			this.set_default_size(res_dim[0], res_dim[1]);
		}
	}

	// Applies a change already written into `opts' by Opts.set_live() to
	// the live window, for the handful of fields where that takes an
	// explicit GTK call -- everything else in LIVE_SETTABLE (isize,
	// maxlbl, center, horiz, stay, notooltip) is already read fresh at
	// the point it's next used (an item pushed after this point, or the
	// next tooltip/focus-out), so needs nothing further here.
	public bool set_live_opt(string key, string value) {
		// Parsing and validating only touches `opts' and is the answer
		// the caller (reading stdin, on its own thread) needs right now;
		// what it means for the widgets runs on the main thread, in
		// order with the items already queued.
		if (!this.opts.set_live(key, value)) return false;
		this.run_ui(() => {
			this.apply_live_opt(key);
			return false;
		});
		return true;
	}

	private void apply_live_opt(string key) {
		switch (key) {
		case "title":
			this.title = this.opts.title;
			break;
		case "dims":
			this.apply_dims();
			break;
		case "css":
			this.load_css();
			break;
		case "maxcols":
			this.items_cont.set_maxcols(this.opts.maxcols);
			break;
		case "maxtoolbar":
			this.rebuild_toolbar();
			break;
		case "full":
			if (this.opts.full) {
				this.fullscreen();
			} else {
				this.unfullscreen();
			}
			break;
		default:
			break;
		}
	}

	private void build_real() {
		this.set_keep_above(true);
		this.gravity = Gdk.Gravity.CENTER;
        this.set_position(Gtk.WindowPosition.CENTER);

		if (this.opts.title != null) {
			this.title = this.opts.title;
		} else if (this.opts.prompt != null) {
			this.title = this.opts.prompt;
		} else {
			this.title = "Menu";
		}

		this.destroy.connect(main_end);
		this.key_press_event.connect(this.on_key);
		this.focus_out_event.connect(this.on_focus_out);

		if (this.opts.multi) {
			// Confirmed empirically that a window-level button-press-event
			// reliably fires for a click anywhere -- on an item, or on
			// empty space, including space outside the flowbox's own
			// occupied area (which a handler on the flowbox itself
			// wouldn't see, since it only covers its own bounds). One
			// hook here covers every case "any mouse click" needs to.
			this.button_press_event.connect((ev) => {
				this.items_cont.hide_nav_cursor();
				return false; // don't consume; native click handling still applies
			});
		}

		this.load_css();

		var screen = this.get_screen();

		// transparent window
		if (!this.opts.solid) {
			var visual = screen.get_rgba_visual();
			if (visual != null && screen.is_composited())
				this.set_visual(visual);
			this.set_app_paintable(true);
		}

		// layout
		var main_container = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);
        var outer_box      = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);
		this.items_cont    = new ItemsContainer(this);

		main_container.set_property("name", "maincontainer");

		this.toolbar_row = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 5);
		this.toolbar_row.set_property("name", "toolbar");

		if (this.opts.prompt != null) {
			var p = new Label(this.opts.prompt);
			p.set_property("name", "prompt");
			p.set_halign(Gtk.Align.START);
			this.toolbar_row.pack_start(p, false, false, 0);
		}

		if (!this.opts.nosearch) {
			this.search_entry = new Gtk.SearchEntry();
			this.search_entry.set_property("name", "searchbox");
			this.search_entry.set_sensitive(true);
			this.search_entry.changed.connect(this.on_search_change);
			this.search_entry.focus_in_event.connect(this.on_search_focus_in);
			this.toolbar_row.pack_start(this.search_entry, true, true, 0);
		}

		if (this.opts.multi && this.opts.done != null &&
			this.opts.done.length > 0) {
			var done_btn = new Gtk.Button.with_label(this.opts.done);
			done_btn.set_property("name", "donebtn");
			done_btn.clicked.connect(() => this.items_cont.finish_multi());
			this.toolbar_row.pack_start(done_btn, false, true, 0);
		}

		outer_box.pack_start(this.toolbar_row, false, false, 0);
		outer_box.pack_start(this.items_cont.box(), true, true, 0);

		main_container.pack_start(outer_box, true, true, 0);
		this.add(main_container);

		// initial cursor position
		this.cursor_pos(out this.cursor_x, out this.cursor_y);

		// auto opts
		this.opts.auto_set(this.geometry().width);

		this.apply_dims();

		this.show_win();
	}

	private int parse_dim_value(string s, int geo_dim) {
		if (s.has_suffix("%")) {
			return (int) (float.parse(s[:-1]) * geo_dim / 100);
		} else if (s.has_suffix("i")) {
			return (int) (float.parse(s[:-1]) * this.opts.isize);
		} else {
			return int.parse(s);
		}
	}

	private int parse_dim_token(string token, int geo_dim) {
		if (token.has_prefix("min(") || token.has_prefix("max(")) {
			bool is_min = token.has_prefix("min(");
			string[] parts = token[4:-1].split(",");
			int a = parse_dim_value(parts[0].strip(), geo_dim);
			int b = parse_dim_value(parts[1].strip(), geo_dim);
			return is_min ? int.min(a, b) : int.max(a, b);
		} else {
			return parse_dim_value(token, geo_dim);
		}
	}

	private int[] parse_dims(string dims, int geo_w, int geo_h) {
		int[] geo_arr = {geo_w, geo_h};
		int[] res_dim = {0, 0};
		string[] d = dims.contains("*") ? dims.split("*") : dims.split("x");
		for (int i = 0; i < 2; ++i) {
			res_dim[i] = parse_dim_token(d[i].strip(), geo_arr[i]);
		}
		return res_dim;
	}

	public void cursor_pos(out int x, out int y) {
		Gdk.Display display = this.get_screen().get_display();
		Seat        seat    = display.get_default_seat();
		Device?     mouse   = seat.get_pointer();
		if (mouse != null) {
			Gdk.Window wing = display.get_default_group();
			wing.get_device_position(mouse, out x, out y, null);
		} else {
			x = y = -1;
		}
	}

	private Gdk.Rectangle geometry() {
		Gdk.Rectangle geo = {0};
		// Gdk.Window  active  = screen.get_active_window();
		// Gdk.Monitor monitor = display.get_monitor_at_window(active);
		// Since the above is deprecated and no alternatives were found,
		// we work around by getting the monitor at the current position
		// of the cursor's device
		Gdk.Screen  screen  = this.get_screen();
		Gdk.Display display = screen.get_display();
		int x, y;
		this.cursor_pos(out x, out y);
		if (x != -1 && y != -1) {
			Gdk.Monitor monitor = display.get_monitor_at_point(x, y);
			geo = monitor.get_geometry();
		}
		if (geo.width == 0 || geo.height == 0) {
			geo.width  = 1920;
			geo.height = 1080;
		}
		return geo;
	}

	private void on_search_change(Gtk.Editable self) {
		if (this.items_cont != null) {
			this.items_cont.unselect();
			this.items_cont.update();
		}
	}

	private bool on_search_focus_in(Gtk.Widget self, Gdk.EventFocus ev) {
		this.items_cont.unselect();
		return false;
	}

	private static bool search_char_allowed(char target) {
		string ok = "qwertyuiopasdfghjklzxcvbnm1234567890 $";
		for (int i = 0; i < ok.length; ++i) {
			if (target == ok[i]) {
				return true;
			}
		}
		return false;
	}

	private bool on_key(Gtk.Widget self, Gdk.EventKey ev) {
		// Both guarded the same way as search's own char/backspace
		// redirects below: only while an item, not the search box, has
		// focus -- typing space while actually typing a search query
		// must stay a literal space, and ctrl-a while in the entry
		// should still mean "select all text", not "select all items".
		// Also step aside, for space and enter specifically, whenever a
		// button currently has focus (a toolbar item, "More", or Done,
		// all reachable via F10/Tab/Alt+letter) -- otherwise this would
		// swallow the key before it ever reaches the button's own,
		// native space/enter-activates-me handling.
		if (this.opts.multi &&
			(this.search_entry == null || !this.search_entry.has_focus) &&
			!(this.get_focus() is Gtk.Button) &&
			ev.keyval == Gdk.Key.space) {
			var focused = this.get_focus() as Gtk.FlowBoxChild;
			if (focused != null) {
				this.items_cont.toggle_child(focused);
			}
			return true;

		} else if (this.opts.multi &&
				   (this.search_entry == null || !this.search_entry.has_focus) &&
				   (ev.state & Gdk.ModifierType.CONTROL_MASK) != 0 &&
				   (ev.keyval == Gdk.Key.a || ev.keyval == Gdk.Key.A)) {
			this.items_cont.toggle_select_all();
			return true;

		} else if (this.search_entry != null           &&
				   !this.search_entry.has_focus        &&
				   (ev.state & Gdk.ModifierType.MOD1_MASK) == 0 &&
				   ev.str != null && ev.str.length > 0 &&
				   search_char_allowed(ev.str[0])) {
			this.search_entry.text += ev.str;
			this.search_entry.grab_focus();
			this.search_entry.set_position(-1);
			return true;

		} else if (this.search_entry != null         &&
				   !this.search_entry.has_focus      &&
				   (ev.state & Gdk.ModifierType.MOD1_MASK) == 0 &&
				   this.search_entry.text.length > 0 &&
				   ev.keyval == Gdk.Key.BackSpace) {
			this.search_entry.text = this.search_entry.text[:-1];
			this.search_entry.grab_focus();
			this.search_entry.set_position(-1);
			return true;

		} else if (this.search_entry != null &&
				   !(this.get_focus() is Gtk.Button) &&
				   ev.keyval == Gdk.Key.Return) {
			var txt = this.search_entry.text;
			if (txt.has_prefix("$")) {
				system(txt[1:]);
				main_end();
			} else if (this.opts.multi) {
				this.items_cont.finish_multi();
			} else {
				Item i = this.items_cont.selected_item();
				if (i != null) {
					this.items_cont.launch(i);
				} else if (txt != null && txt.length > 0) {
					this.items_cont.launch_first();
					// launch_first() -> launch() -> launch_now() already
					// exits on its own when an item existed to launch and
					// --oneshot is on; this covers the remaining case --
					// nothing matched, so launch_now() was never reached
					// -- while still respecting --nooneshot
					if (this.opts.oneshot) main_end();
				}
			}
			return true;

		} else if (ev.keyval == Gdk.Key.Escape) {
			if (this.search_entry != null &&
				this.search_entry.text.length > 0) {
				this.search_entry.text = "";
			} else {
				main_end();
			}
			return true;

		} else if (ev.keyval == Gdk.Key.F10) {
			// The conventional key for jumping keyboard focus to a
			// toolbar/menu bar (alongside each item's own Alt+letter
			// mnemonic, wired up in rebuild_toolbar()). Prompt/search
			// are skipped on purpose -- F10 targets the toolbar's own
			// actions, and the search box already has its own,
			// always-available path to focus (just start typing).
			foreach (unowned var w in this.toolbar_row.get_children()) {
				if (w is Gtk.Button) {
					w.grab_focus();
					break;
				}
			}
			return true;

		} else if (ev.keyval == Gdk.Key.Right ||
				   ev.keyval == Gdk.Key.Left  ||
				   ev.keyval == Gdk.Key.Up    ||
				   ev.keyval == Gdk.Key.Down) {
			Item i = this.items_cont.selected_item();
			if (i == null) {
				if (ev.keyval == Gdk.Key.Right ||
					ev.keyval == Gdk.Key.Down) {
					this.items_cont.select_first();
				} else if (ev.keyval == Gdk.Key.Left ||
						   ev.keyval == Gdk.Key.Up) {
					this.items_cont.select_last();
				}
				this.items_cont.mark_nav_cursor(this.items_cont.selected_child());
				return true;

			} else if (ev.keyval == Gdk.Key.Left ||
					   ev.keyval == Gdk.Key.Up) {
				// first_item() is null when the filter matches nothing
				Item first = this.items_cont.first_item();
				if (first == null || first.i == i.i) {
					this.items_cont.select_last();
					this.items_cont.mark_nav_cursor(this.items_cont.selected_child());
					return true;
				}

			} else if (ev.keyval == Gdk.Key.Right ||
					   ev.keyval == Gdk.Key.Down) {
				Item last = this.items_cont.last_item();
				if (last == null || last.i == i.i) {
					this.items_cont.select_first();
					this.items_cont.mark_nav_cursor(this.items_cont.selected_child());
					return true;
				}
			}

			// go to next or prev line on right or left and the beginning or
			// end of the line
			if (ev.keyval == Gdk.Key.Right ||
				ev.keyval == Gdk.Key.Left) {

				var child = this.items_cont.selected_child();
				bool forward = (ev.keyval == Gdk.Key.Right);

				// No selection yet, or it's pointing at something the current
				// filter has hidden: just jump to an end and consume the key.
				if (!ItemsContainer.child_shown(child)) {
					if (forward) {
						this.items_cont.select_first();
					} else {
						this.items_cont.select_last();
					}
					this.items_cont.mark_nav_cursor(this.items_cont.selected_child());
					return true;
				}

				int delta = forward ? 1 : -1;
				int idx = child.get_index() + delta;
				Gtk.FlowBoxChild target = this.items_cont.get_child_at_index(idx);

				// NOTE: `visible' is not the filter state. Filtered out
				// children keep `visible == true' and are hidden through
				// gtk_widget_set_child_visible() instead
				while (target != null && !ItemsContainer.child_shown(target)) {
					// NOTE: be careful, this can be O(n)
					idx += delta;
					target = this.items_cont.get_child_at_index(idx);
				}

				if (target == null) {
					// already at the first/last visible item; let the default
					// handler run (e.g. so focus can leave the flowbox)
					return false;
				}

				this.items_cont.select_child(target);
				this.items_cont.mark_nav_cursor(target);
				return true;

			} else if (this.opts.multi &&
					   (ev.keyval == Gdk.Key.Up || ev.keyval == Gdk.Key.Down)) {
				// Up/Down normally falls through to `return false' below
				// and lets FlowBox's own native keynav move focus a row
				// at a time -- confirmed empirically that this also
				// selects the newly-focused child in MULTIPLE mode,
				// which is exactly what navigating-without-selecting
				// must avoid, so multi mode gets a hand-rolled version
				// here instead, mirroring Left/Right above but moving to
				// the closest item in the row above/below (row_neighbor()
				// reads the real on-screen layout, not just opts.maxcols,
				// which is only a ceiling FlowBox may reflow under).
				var child = this.items_cont.selected_child();
				bool forward = (ev.keyval == Gdk.Key.Down);

				if (!ItemsContainer.child_shown(child)) {
					if (forward) {
						this.items_cont.select_first();
					} else {
						this.items_cont.select_last();
					}
					this.items_cont.mark_nav_cursor(this.items_cont.selected_child());
					return true;
				}

				var target = this.items_cont.row_neighbor(child, forward);

				if (target == null) {
					// already at the top/bottom row: consume the key
					// rather than falling through to native keynav,
					// which would select whatever it focuses next
					return true;
				}

				this.items_cont.select_child(target);
				this.items_cont.mark_nav_cursor(target);
				return true;
			}

			return false;
		}

		return false;
	}

	private bool on_focus_out(Gtk.Widget self, Gdk.EventFocus ev) {
		if (!this.opts.stay)
			main_end();
		return false;
	}

	public void loading_update() {
		if (this.search_entry == null) {
			return;
		}
		string txt;
		if (this.items.length == 0) {
			txt = "Loading...";
		} else {
			txt = "Loading " +
				this.items.length.to_string() +
				" items...";
		}
		this.search_entry.set_placeholder_text(txt);
	}

	public void loading_end() {
		// queued behind every push, so it always lands after the last one
		this.run_ui(() => {
			this.loading_dirty = false;
			if (this.search_entry != null) {
				this.search_entry.set_placeholder_text(null);
			}
			return false;
		});
	}

	private void push_real(Item item) {
		if (item.where == "toolbar") {
			this.push_toolbar_item(item);
			return;
		}

		if (item.id != "" && this.id_index.has_key(item.id)) {
			int idx = this.id_index[item.id];
			item.i = idx;
			this.items[idx] = item;
			this.items_cont.replace_at(idx, item);
		} else {
			item.i = this.items.length;
			this.items += item;
			this.items_cont.push(item);
			if (item.id != "") {
				this.id_index[item.id] = item.i;
			}

			// set initial index (an append only; a replacement doesn't
			// change how many items there are, so this wouldn't apply)
			if (this.opts.index >= 0 &&
				this.items.length - 1 == this.opts.index) {
				this.items_cont.select_n(this.opts.index);
			}
		}
	}

	// where=toolbar (dmenu.vala's frag_apply_item()). A non-empty id
	// already present replaces that item in place (same position in
	// toolbar_items, so the same visible-vs-overflow slot after
	// rebuilding) instead of adding a new one -- mirroring push_real()'s
	// id-based replace for content items, just against the toolbar's
	// own, separate list.
	private void push_toolbar_item(Item item) {
		item.win = this;

		if (item.id != "") {
			for (int i = 0; i < this.toolbar_items.size; i++) {
				if (this.toolbar_items[i].id == item.id) {
					this.toolbar_items[i] = item;
					this.rebuild_toolbar();
					return;
				}
			}
		}

		this.toolbar_items.add(item);
		this.rebuild_toolbar();
	}

	// Picks the first letter of `name' (case-insensitively) not already
	// in `used', for the typical Alt+letter convention for
	// keyboard-accessible toolbar/menu actions. Returns it lowercased,
	// or null if every letter is already taken. `escaped' is `name'
	// with any literal underscore doubled first (GTK's own convention
	// for one, so it isn't itself mistaken for a mnemonic marker) and,
	// if a letter was found, a single `_' inserted before it -- for a
	// widget that shows the label itself (Gtk.Label.with_mnemonic()
	// renders that underlined and wires up Alt+letter on its own).
	// A widget with no visible label of its own (the icon-only More
	// button) instead uses the returned letter directly with
	// Gdk.keyval_from_name() and Gtk.Window.add_mnemonic().
	private static string? assign_mnemonic(string name, Gee.HashSet<string> used, out string escaped) {
		string esc = name.replace("_", "__");
		for (int i = 0; i < esc.length; i++) {
			unichar c = esc[i];
			if (!c.isalnum()) continue;
			string lower = c.tolower().to_string();
			if (used.contains(lower)) continue;
			used.add(lower);
			escaped = esc[:i] + "_" + esc[i:];
			return lower;
		}
		escaped = esc;
		return null;
	}

	// Rebuilds the toolbar's item buttons from scratch out of
	// toolbar_items, the ordered source of truth -- simplest way to keep
	// the visible-vs-overflow split, and every mnemonic letter, correct
	// and collision-free after any push/replace/delete, given how few
	// toolbar items there typically are. The first opts.maxtoolbar
	// become direct buttons; the rest, if any, go into one "More"
	// button's menu. Only removes toolbar_packed's own widgets --
	// prompt/search/done also live in toolbar_row, untouched here.
	private void rebuild_toolbar() {
		foreach (var w in this.toolbar_packed) {
			this.toolbar_row.remove(w);
		}
		this.toolbar_packed.clear();

		int max = this.opts.maxtoolbar;
		int visible = (max < 0 || this.toolbar_items.size <= max)
			? this.toolbar_items.size : max;

		var used_mnemonics = new Gee.HashSet<string>();
		for (int i = 0; i < visible; i++) {
			string escaped;
			assign_mnemonic(this.toolbar_items[i].name, used_mnemonics, out escaped);
			var btn = this.toolbar_items[i].toolbar_widget(escaped);
			this.toolbar_row.pack_start(btn, false, false, 0);
			this.toolbar_packed.add(btn);
		}

		if (visible < this.toolbar_items.size) {
			string escaped;
			string? letter = assign_mnemonic("More", used_mnemonics, out escaped);
			var more_btn = this.build_more_button(visible, letter);
			this.toolbar_row.pack_start(more_btn, false, false, 0);
			this.toolbar_packed.add(more_btn);
		}

		this.toolbar_row.show_all();
	}

	// The overflow button for toolbar_items[overflow_start:] -- icon
	// only (no label to keep it compact; "More" still reaches it as its
	// tooltip and accessible name), opening a plain popup Gtk.Menu, one
	// icon+label MenuItem per overflow item (Item.toolbar_menu_item()),
	// on click. Still keyboard-reachable three ways: Tab/F10 to focus it
	// then Enter/Space (standard button activation), or its own
	// Alt+letter mnemonic -- registered directly via add_mnemonic()
	// since, with no visible label here, there's no text to underline
	// the way toolbar_widget()'s Gtk.Label.with_mnemonic() does. Arrow
	// keys and Enter inside the open menu are standard GTK behavior,
	// nothing extra needed for those.
	private Gtk.Button build_more_button(int overflow_start, string? mnemonic_letter) {
		var btn = new Gtk.Button();
		btn.set_property("name", "moretoolbar");
		btn.set_tooltip_text("More");
		var icon = new Gtk.Image.from_icon_name("view-more-symbolic", Gtk.IconSize.BUTTON);
		btn.add(icon);

		if (mnemonic_letter != null) {
			uint keyval = Gdk.keyval_from_name(mnemonic_letter);
			if (keyval != 0) {
				this.add_mnemonic(keyval, btn);
			}
		}

		btn.clicked.connect(() => {
			var menu = new Gtk.Menu();
			for (int i = overflow_start; i < this.toolbar_items.size; i++) {
				var it = this.toolbar_items[i];
				var mi = it.toolbar_menu_item();
				menu.add(mi);
			}
			menu.show_all();

			// Popping up the menu moves focus to it -- a separate
			// top-level X window -- which would otherwise trigger
			// on_focus_out()'s main_end() the same as genuinely losing
			// focus to an unrelated window, even without --stay.
			bool old_stay = this.opts.stay;
			this.opts.stay = true;
			menu.deactivate.connect(() => this.opts.stay = old_stay);

			menu.popup_at_widget(btn, Gdk.Gravity.SOUTH_WEST, Gdk.Gravity.NORTH_WEST, null);
		});
		return btn;
	}

	private void delete_by_id_real(string id) {
		if (id == "") return;

		for (int i = 0; i < this.toolbar_items.size; i++) {
			if (this.toolbar_items[i].id == id) {
				this.toolbar_items.remove_at(i);
				this.rebuild_toolbar();
				return;
			}
		}

		if (!this.id_index.has_key(id)) return;
		int idx = this.id_index[id];
		this.items_cont.remove_at(idx);
		this.id_index.unset(id);

		// every item after `idx' shifts down by one, in both the array
		// and its own `.i', to match GTK's own reindexing of the
		// flowbox once the widget at `idx' is gone
		var new_items = new Item[this.items.length - 1];
		for (int i = 0; i < this.items.length; i++) {
			if (i == idx) continue;
			int new_i = i < idx ? i : i - 1;
			this.items[i].i = new_i;
			new_items[new_i] = this.items[i];
		}
		this.items = new_items;

		// ...and so does id_index's own record of anything past `idx'
		var to_shift = new Gee.ArrayList<string>();
		foreach (var k in this.id_index.keys) {
			if (this.id_index[k] > idx) to_shift.add(k);
		}
		foreach (var k in to_shift) {
			this.id_index[k] = this.id_index[k] - 1;
		}

		this.items_cont.update();
	}

	// cmd=delete id=... (dmenu.vala's frag_dispatch_cmd()). A non-matching
	// id is a silent no-op, the same leniency push_real()'s id-based
	// replace already has -- e.g. a script re-sending `cmd=delete
	// id=battery' after that item is already gone shouldn't be an error.
	public void delete_by_id(string id) {
		this.run_ui(() => {
			this.delete_by_id_real(id);
			return false;
		});
	}

	private void delete_all_real() {
		this.items_cont.remove_all();
		this.items = {};
		this.id_index.clear();

		this.toolbar_items.clear();
		this.rebuild_toolbar();

		this.show_all();
	}

	// cmd=delete-all (dmenu.vala's frag_dispatch_cmd()).
	public void delete_all() {
		this.run_ui(() => {
			this.delete_all_real();
			return false;
		});
	}

	public void push(Item item, bool loading=false) {
		this.run_ui(() => {
			this.push_real(item);
			if (loading) {
				this.loading_dirty = true;
			}
			return false;
		});
	}

	private void show_win() {
		if (this.opts.floating) {
			// Trick to hint tiling window managers (i3, sway, etc.) to
			// float this window rather than tile it: many of them decide
			// floating vs. tiled at map time based on whether the window
			// is resizable, so toggling it false -> true around show_all()
			// gets it treated as floating.
			this.resizable = false;
			this.show_all();
			this.resizable = true;
		} else {
			// --nofloating: skip the trick above, so the window maps as an
			// ordinary resizable window and tiling WMs tile it normally.
			this.show_all();
		}
		if (this.opts.full) {
			this.fullscreen();
		}
	}
}
