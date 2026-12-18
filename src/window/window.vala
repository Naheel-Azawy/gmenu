using Gtk;
using Gdk;
using GLib;
using Pango;
using Gee;

// return true to stop delegating
delegate bool OnLaunch(Item item);
delegate void OnYesNo(bool yes);

// A key press: key value, modifiers and the character it types, if any
class KeyEv {
	public uint keyval;
	public Gdk.ModifierType state;
	public string? str = null; // the character typed, if any

	public KeyEv(uint keyval, Gdk.ModifierType state) {
		this.keyval = keyval;
		this.state  = state;

		unichar c = Gdk.keyval_to_unicode(keyval);
		// control combinations are commands, not characters
		if (c != 0 && c >= 0x20 && c != 0x7f &&
			(state & (Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.ALT_MASK)) == 0) {
			this.str = c.to_string();
		}
	}
}

class GMenuWin : Gtk.Window {
	// the parts of the window that live in their own classes (src/window/)
	internal UiQueue    queue;
	internal Feed       feed;
	internal Events     events;
	internal Search     search;
	internal Views      views;
	internal Geometry   geo;
	internal Layout     layout;
	internal ClipGlue   clip;
	internal Watcher    watcher;
	internal Popups     popups;
	internal Toolbar    toolbar;
	internal StatusLine status;
	internal Panes      panes;
	internal Keys       keys;

	public Opts opts = new Opts();

	public OnLaunch        onlaunch     = null;
	public Item[]          items        = null;
	public ItemsContainer  items_cont   = null;
	public ModelList?      srv          = null; // --server's list (model engine)
	public Gtk.SearchEntry search_entry = null;

	// used to avoid selection in initial hover
	public int cursor_x = -1;
	public int cursor_y = -1;

	public int ret = 0;

	// Loads this window's item icons in the background; see icon_loader.vala
	public IconLoader icons = new IconLoader();

	// Tracks the currently-applied CSS provider so a later live update
	// (see load_css()) can remove it before adding its replacement,
	// instead of stacking providers indefinitely.
	private Gtk.CssProvider? _css_provider = null;

	// --- --server mode (see "Server mode" in --help) -------------------
	public   ViewState             vs              = new ViewState();
	// an event is out (or nothing is shown yet): input is ignored
	public   bool                  awaiting        = true;
	public   double                hover_x         = -1;
	public   double                hover_y         = -1;
	internal int                   view_id         = 0;
	internal bool                  suppress_search = false;
	internal Gtk.Label?            prompt_label    = null;
	internal Gtk.Label?            header_label    = null;
	internal Gtk.Stack?            stack           = null;
	internal Gtk.Paned?            split_box       = null;
	public   StateStore?           state           = null;
	internal ActionBar?            abar            = null;
	internal EmptyNote?            empty_note      = null;
	internal SideBar?              sidebar         = null;
	internal StatusBar?            statusbar       = null;
	internal JobsBar?              jobsbar         = null;
	// values to mark when the view is filled
	internal Gee.ArrayList<string> pending_marks   = new Gee.ArrayList<string>();
	internal Gtk.Paned?            side_split      = null;
	// over the body: the sidebar of a narrow window
	internal Gtk.Overlay?          body_ov         = null;
	// dims the list behind it; a click closes it
	internal Gtk.Widget?           side_scrim      = null;
	internal PreviewPane?          preview_pane    = null;
	internal TextPane?             text_pane       = null;
	internal TextFollow?           follow          = null;
	internal uint                  busy_timer      = 0;
	private  bool                  was_active      = false;

	// the parts of the window that live in their own classes
	construct {
		this.queue    = new UiQueue(this);
		this.feed     = new Feed(this);
		this.events   = new Events(this);
		this.search   = new Search(this);
		this.views    = new Views(this);
		this.geo      = new Geometry(this);
		this.layout   = new Layout(this);
		this.clip     = new ClipGlue(this);
		this.watcher  = new Watcher(this);
		this.popups   = new Popups(this);
		this.toolbar  = new Toolbar(this);
		this.status   = new StatusLine(this);
		this.panes    = new Panes(this);
		this.keys     = new Keys(this);
	}

	public void build() {
		this.queue.run_ui(() => {
			this.build_real();
			return false;
		});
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
		var display = Gdk.Display.get_default();
		if (this._css_provider != null) {
			css_remove_provider(display, this._css_provider);
		}
		var provider = new Gtk.CssProvider();
		provider.parsing_error.connect((sec, err) => {
			stderr.printf("Failed loading CSS: %s\n", err.message);
		});
		provider.load_from_string(css_sum);
		css_add_provider(
			display, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION);
		this._css_provider = provider;
	}

	internal void ensure_state() {
		if (this.state == null && this.opts.state_key != null) {
			this.state = new StateStore(this.opts.state_key);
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
		this.queue.run_ui(() => {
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
			this.geo.apply_dims();
			break;
		case "css":
			this.load_css();
			break;
		case "maxcols":
			this.srv.rows.relayout_factory();
			break;
		case "layout":
			if (this.opts.server) this.layout.apply_layout();
			break;
		case "maxtoolbar":
			this.toolbar.rebuild_toolbar();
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
		if (this.opts.title != null) {
			this.title = this.opts.title;
		} else if (this.opts.prompt != null) {
			this.title = this.opts.prompt;
		} else {
			this.title = "Menu";
		}

		this.build_input();

		this.load_css();

		// transparent window: GTK4 windows are RGBA when there is a
		// compositor. --solid is a CSS class, see style.css
		if (this.opts.solid) {
			this.add_css_class("solid");
		}

		// layout
		var main_container = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);
		var outer_box      = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);
		this.items_cont    = new ItemsContainer(this);
		this.vs.multi      = this.opts.multi;
		this.awaiting      = this.opts.server; // classic modes never wait for a driver

		this.srv = new ModelList(this);
		this.srv.cursor_changed.connect(this.events.on_cursor_changed);

		main_container.set_property("name", "maincontainer");

		this.build_search_row();
		this.build_action_bar(outer_box);
		this.build_body(outer_box);

		box_pack(main_container, outer_box, true);
		this.child = this.build_overlays(main_container);

		this.init_layout_state();
		this.geo.apply_dims();

		this.show_win();
	}

	// closing, keys, mouse buttons, wheel and losing focus
	private void build_input() {
		this.close_request.connect(() => {
			main_end();
			return false;
		});

		// before the focused widget sees a key, as GTK3's key-press-event
		// on the window was
		var keys = new Gtk.EventControllerKey();
		keys.propagation_phase = Gtk.PropagationPhase.CAPTURE;
		keys.key_pressed.connect((kv, kc, st) => {
			var ev = new KeyEv(kv, st);
			return this.opts.server ? this.keys.on_key_server(ev) : this.keys.on_key(ev);
		});
		((Gtk.Widget) this).add_controller(keys);

		if (this.opts.server) {
			// the other mouse buttons are keys too: mouse-2, mouse-8, mouse-9
			var mc = new Gtk.GestureClick();
			mc.button = 0;
			mc.propagation_phase = Gtk.PropagationPhase.CAPTURE;
			mc.pressed.connect((n, x, y) => {
				uint b = mc.get_current_button();
				if (b == 1 || b == 3) return;
				this.on_mouse_button(b, mc.get_current_event_state(), x, y);
			});
			((Gtk.Widget) this).add_controller(mc);

			// ctrl + wheel zooms
			var sc = new Gtk.EventControllerScroll(Gtk.EventControllerScrollFlags.VERTICAL);
			sc.propagation_phase = Gtk.PropagationPhase.CAPTURE;
			sc.scroll.connect((dx, dy) => {
				if ((sc.get_current_event_state() & Gdk.ModifierType.CONTROL_MASK) == 0) return false;
				if (this.awaiting || this.vs.kind != "items") return true;
				this.layout.zoom(dy < 0 ? 1 : -1);
				return true;
			});
			((Gtk.Widget) this).add_controller(sc);
		}

		this.notify["is-active"].connect(() => {
			if (this.is_active) {
				this.was_active = true;
			} else if (this.was_active) {
				this.on_focus_out();
			}
		});
	}

	// prompt, search box, Done button and layout button of the toolbar row
	private void build_search_row() {
		this.toolbar.toolbar_row = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 5);
		this.toolbar.toolbar_row.set_property("name", "toolbar");

		if (this.opts.prompt != null || this.opts.server) {
			var p = new Label(this.opts.prompt ?? "");
			p.set_property("name", "prompt");
			p.set_halign(Gtk.Align.START);
			if (this.opts.prompt == null) p.visible = false;
			box_pack(this.toolbar.toolbar_row, p);
			this.prompt_label = p;
		}

		if (!this.opts.nosearch) {
			this.search_entry = new Gtk.SearchEntry();
			this.search_entry.set_property("name", "searchbox");
			this.search_entry.set_sensitive(true);
			this.search_entry.changed.connect(this.search.on_search_change);
			var fc = new Gtk.EventControllerFocus();
			fc.enter.connect(this.search.on_search_focus_in);
			this.search_entry.add_controller(fc);
			this.search_entry.changed.connect(this.search.on_search_visibility);
			var lf = new Gtk.EventControllerFocus();
			lf.leave.connect(this.search.on_search_leave);
			this.search_entry.add_controller(lf);
			if (!this.opts.server) box_pack(this.toolbar.toolbar_row, this.search_entry, true);
		}

		if (this.opts.multi && this.opts.done != null &&
			this.opts.done.length > 0) {
			var done_btn = new Gtk.Button.with_label(this.opts.done);
			done_btn.set_property("name", "donebtn");
			done_btn.clicked.connect(() => this.items_cont.finish_multi());
			box_pack(this.toolbar.toolbar_row, done_btn);
		}

		if (this.opts.server) {
			this.layout.layout_btn = new Gtk.Button();
			this.layout.layout_btn.set_property("name", "layoutbtn");
			this.layout.layout_btn.set_can_focus(false);
			this.layout.layout_btn.add_css_class("flat");
			this.layout.layout_btn.add_css_class("gmenu-tool");
			this.layout.layout_btn.set_tooltip_text("Switch between list and grid view");
			this.layout.layout_btn.clicked.connect(this.layout.toggle_layout);
			box_pack(this.toolbar.toolbar_row, this.layout.layout_btn);
		}

	}

	// --server: the bar with tools, path and search (in the header bar or above the list)
	private void build_action_bar(Gtk.Box outer_box) {
		if (this.opts.server) {
			this.abar = new ActionBar();
			this.abar.activated.connect((k) => {
				string act = this.abar.act_of(k);
				if (act != "") this.keys.run_action(act, k); else this.events.emit("key", k);
			});
			this.abar.menu_requested.connect((name, w, left) => {
				var pm = this.popups.build_menu(name, w);
				if (pm != null) pm.popup_below(left);
			});
			if (this.search_entry != null) {
				this.abar.attach_search(this.search_entry);
				this.abar.search_toggled.connect((on) => this.search.show_search(on));
			}
			this.abar.attach_extra(this.toolbar.toolbar_row);
			this.abar.path.edit_requested.connect(this.search.edit_path);
			this.abar.path.navigate.connect((p) => this.events.emit("key", event_arg("path:", p)));
			this.abar.path.dropped.connect((v, m, p) => this.events.dnd_drop(v, m, p));
			this.abar.path.edited.connect((t) => this.events.emit("key", event_arg("path-edit:", t)));
			this.abar.path.edit_finished.connect(() => this.search.focus_content());
			if (this.opts.headerbar) {
				var hb = new Gtk.HeaderBar();
				hb.set_title_widget(this.abar);
				hb.show_title_buttons = true;
				this.abar.add_css_class("in-headerbar");
				this.set_titlebar(hb);
			} else {
				box_pack(outer_box, this.abar);
			}
		}
	}

	// the list: with --server inside sidebar, preview, jobs and status bars
	private void build_body(Gtk.Box outer_box) {
		if (!this.opts.server) box_pack(outer_box, this.toolbar.toolbar_row);
		if (this.opts.server) {
			this.header_label = new Gtk.Label("");
			this.header_label.set_property("name", "header");
			this.header_label.set_halign(Gtk.Align.START);
			this.header_label.set_ellipsize(Pango.EllipsizeMode.START);
			this.header_label.set_margin_start(24);
			this.header_label.set_margin_end(24);
			this.header_label.set_margin_bottom(8);
			this.header_label.visible = false;
			box_pack(outer_box, this.header_label);

			this.preview_pane = new PreviewPane();
			this.preview_pane.visible = false;
			this.split_box = new Gtk.Paned(Gtk.Orientation.HORIZONTAL);
			this.split_box.set_wide_handle(true);
			this.split_box.set_resize_start_child(true);
			this.split_box.set_resize_end_child(true);
			this.split_box.set_shrink_start_child(false);
			this.split_box.set_shrink_end_child(false);
			this.split_box.set_start_child(this.srv.box());
			this.split_box.set_end_child(this.preview_pane);
			this.split_box.notify["position"].connect(this.panes.on_split_moved);
			this.panes.watch_drag(this.split_box);

			this.text_pane = new TextPane();
			this.stack = new Gtk.Stack();
			this.stack.add_named(this.split_box, "items");
			this.stack.add_named(this.text_pane, "text");

			// "nothing here" over the list
			this.empty_note = new EmptyNote();
			var stack_ov = new Gtk.Overlay();
			stack_ov.child = this.stack;
			stack_ov.add_overlay(this.empty_note);

			this.sidebar = new SideBar();
			this.sidebar.activated.connect((v) => {
				this.panes.side_close(); // the sidebar of a narrow window goes once used
				this.events.emit("key", event_arg("side:", v));
			});
			this.sidebar.eject.connect((v) => this.events.emit("key", event_arg("side-eject:", v)));
			this.sidebar.dropped.connect((v, m, p) => this.events.dnd_drop(v, m, p));
			this.sidebar.context.connect((v) => this.events.emit("key", event_arg("side-menu:", v)));
			this.side_split = new Gtk.Paned(Gtk.Orientation.HORIZONTAL);
			this.side_split.set_wide_handle(true);
			this.side_split.set_resize_start_child(false);
			this.side_split.set_resize_end_child(true);
			this.side_split.set_shrink_start_child(false);
			this.side_split.set_shrink_end_child(false);
			this.side_split.set_start_child(this.sidebar);
			this.side_split.set_end_child(stack_ov);
			this.side_split.notify["position"].connect(this.panes.on_side_moved);
			this.panes.watch_drag(this.side_split);
			this.add_tick_callback(() => {
				int w = this.get_width();
				if (w != this.panes.last_w) {
					this.panes.last_w = w;
					this.panes.update_panes();
				}
				return GLib.Source.CONTINUE;
			});
			// a narrow window shows the sidebar over the list (Panes moves it)
			var scrim = new Gtk.Box(Gtk.Orientation.VERTICAL, 0);
			scrim.add_css_class("side-scrim");
			scrim.visible = false;
			var sc = new Gtk.GestureClick();
			sc.pressed.connect(() => this.panes.side_close());
			scrim.add_controller(sc);
			this.side_scrim = scrim;
			this.body_ov = new Gtk.Overlay();
			this.body_ov.child = this.side_split;
			this.body_ov.add_overlay(scrim);
			box_pack(outer_box, this.body_ov, true);

			this.jobsbar = new JobsBar();
			this.jobsbar.cancel.connect((id) => this.events.send_event("key", "job-cancel:" + id, new string[0], false, false));
			box_pack(outer_box, this.jobsbar);
			this.statusbar = new StatusBar();
			box_pack(outer_box, this.statusbar);
			this.srv.stats_changed.connect(this.status.schedule_status);
		} else {
			// a list alone (apps, power, dmenu): clear of the window's edges
			this.srv.box().margin_start = this.srv.box().margin_end = Panes.EDGE_GAP;
			box_pack(outer_box, this.srv.box(), true);
		}

	}

	// dialogs, toasts and choice lists float over everything
	private Gtk.Overlay build_overlays(Gtk.Box main_container) {
		// dialogs (and in a session toasts and lists to choose from) float over everything
		this.popups.dialog = new DialogLayer();
		var root = new Gtk.Overlay();
		root.child = main_container;
		if (this.opts.server) {
			this.popups.dialog.answered.connect((id, key, text) => {
				this.events.send_event("key", "dialog:" + id + ":" + key,
								text != "" ? new string[] { text } : new string[0], true);
			});
			this.popups.toast = new ToastLayer();
			this.popups.toast.action_clicked.connect((id) => this.events.emit("key", "toast:" + id));
			root.add_overlay(this.popups.toast);
			this.popups.choice = new ChoiceLayer();
			this.popups.choice.chosen.connect(this.popups.on_choice);
			this.popups.choice.cancelled.connect((n) => {
				this.events.send_event("key", "menu-cancel:" + n, new string[0], true);
			});
			this.popups.choice.typed.connect((n, t) => {
				this.events.send_event("key", "menu-text:" + n, new string[] { t }, true);
			});
		} else {
			this.popups.dialog.answered.connect((id, key, text) => {
				OnYesNo? cb = (owned) this.popups.confirm_cb;
				this.popups.confirm_cb = null;
				if (cb != null) cb(key == "ok");
				if (this.search_entry != null) this.search_entry.grab_focus();
			});
		}
		root.add_overlay(this.popups.dialog);
		if (this.popups.choice != null) root.add_overlay(this.popups.choice);
		return root;

	}

	// first cursor position, automatic options, and the layout the user left
	private void init_layout_state() {
		// initial cursor position
		this.geo.cursor_pos(out this.cursor_x, out this.cursor_y);

		// auto opts
		this.opts.auto_set(this.geo.geometry().width);
		if (!this.opts.server) this.srv.start_classic();

		// the grid's geometry, for switching back to it from the list
		this.layout.grid_horiz   = this.opts.horiz;
		this.layout.grid_isize   = this.opts.isize;
		this.layout.grid_maxcols = this.opts.maxcols;
		this.layout.grid_maxlbl  = this.opts.maxlbl;
		if (this.opts.server) {
			this.ensure_state();
			if (this.state != null) {
				this.layout.zoom_grid = this.state.get_int("zoom-grid", 0);
				this.layout.zoom_list = this.state.get_int("zoom-list", 0);
				switch (this.state.get_int("layout", 0)) {
				case 1: this.opts.layout = "grid";   break;
				case 2: this.opts.layout = "list";   break;
				case 3: this.opts.layout = "detail"; break;
				default: break;
				}
			}
			this.layout.apply_layout();
		}

	}

	private void on_focus_out() {
		if (!this.opts.stay)
			main_end();
	}

	public void view_begin(int id, string kind, string layout, bool keep_query,
						   bool keep_items = false, string bindset = "") {
		this.queue.run_ui(() => {
			if (this.stack == null) return false;
			this.awaiting = true;
			trace("view-begin %d".printf(id));
			if (this.popups.dialog != null) this.popups.dialog.dismiss();
			if (this.popups.choice != null) this.popups.choice.dismiss();

			var nv = new ViewState();
			nv.keep_items = keep_items && kind == "items" && this.vs != null && this.vs.kind == "items";
			if (nv.keep_items) {
				// the same items, a new chrome: what describes them stays
				var o = this.vs;
				nv.delim = o.delim; nv.display_field = o.display_field;
				nv.value_field = o.value_field; nv.columns = o.columns;
				nv.group_field = o.group_field; nv.base_dir = o.base_dir;
				nv.fileicons = o.fileicons; nv.thumbs = o.thumbs;
				nv.multi = o.multi; nv.preview = o.preview;
				nv.preview_pos = o.preview_pos; nv.sort = o.sort;
			}
			this.pending_marks.clear();
			nv.bindset = bindset;
			nv.id      = id;
			nv.kind    = kind;
			nv.layout  = layout;
			if (keep_query && this.search_entry != null) {
				nv.query = this.search_entry.text;
			}
			this.vs      = nv;
			this.view_id = id;

			if (this.search_entry != null && !keep_query) {
				this.suppress_search = true;
				this.search_entry.text = "";
				this.suppress_search = false;
			}
			if (this.abar != null && !keep_query) this.abar.set_search_on(false);
			if (this.follow != null) {
				this.follow.stop();
				this.follow = null;
			}
			if (!nv.keep_items) {
				this.feed.delete_all_real();
				this.preview_pane.clear();
			}

			if (kind == "text") {
				this.text_pane.clear();
				this.toolbar.toolbar_row.set_visible(false);
				if (this.abar != null) this.abar.set_search_enabled(false);
				this.header_label.set_visible(false);
				this.stack.set_visible_child_name("text");
				this.views.finish_view(); // a text view is live right away
			} else {
				this.toolbar.toolbar_row.set_visible(true);
				if (this.abar != null) this.abar.set_search_enabled(true);
				this.stack.set_visible_child_name("items");
				if (!nv.keep_items) this.srv.begin_fill();
				this.layout.apply_layout();
			}
			return false;
		});
	}

	// ---- window chrome: bars, search, path ----------------------------------

	public void chrome_cmd(string cmd, Gee.HashMap<string, string> f) {
		var fc = new Gee.HashMap<string, string>();
		foreach (var k in f.keys) fc[k] = f[k];
		this.queue.run_ui(() => {
			switch (cmd) {
			case "tool":        this.abar.tool(fc); break;
			case "tool-remove": if (fc.has_key("id")) this.abar.remove_tool(fc["id"]); break;
			case "tool-clear":  this.abar.clear_tools(); break;
			case "menu-item":   this.popups.menus.item(fc); break;
			case "menu-clear":  if (fc.has_key("menu")) this.popups.menus.clear(fc["menu"]); break;
			default: break;
			}
			return false;
		});
	}

	// The entries of a menu, shown to the current selection, as a card to
	// choose from: centred, or at a point of `anchor' (a context menu)
	internal void open_choice(string name, string title, bool filter, bool free, bool wide,
							 Gtk.Widget? anchor, double ax, double ay, bool silent) {
		if (this.busy_timer != 0) { GLib.Source.remove(this.busy_timer); this.busy_timer = 0; }
		if (this.stack != null) this.stack.set_opacity(1.0);
		var list = this.popups.menus.entries(name);
		var shown = new Gee.ArrayList<MenuEntry>();
		bool any = false;
		bool want_sep = false;
		if (list != null) {
			var targets = this.srv.target_items();
			foreach (var e in list) {
				if (e.sep) { want_sep = any; continue; }
				if (!when_holds(e.when, targets, this.vs.base_dir, this.layout.effective_layout())) continue;
				if (want_sep) { var sp = new MenuEntry(); sp.sep = true; shown.add(sp); want_sep = false; }
				any = true;
				if (e.act != "") { int chk = this.popups.action_checked(e.act); if (chk >= 0) e.checked = chk == 1; }
				shown.add(e);
			}
		}
		if (!any) {
			if (!silent) this.events.send_event("key", "menu-cancel:" + name, new string[0], true);
			return;
		}
		int W = this.get_width() > 0 ? this.get_width() : this.geo.win_w;
		int H = this.get_height() > 0 ? this.get_height() : this.geo.win_h;
		this.popups.choice.silent = silent;
		if (anchor != null) {
			var root = this.get_child();
			Graphene.Point p = Graphene.Point.zero();
			if (root != null) {
				Graphene.Point q = Graphene.Point() { x = (float) ax, y = (float) ay };
				if (!anchor.compute_point(root, q, out p)) p = q;
			}
			int width = int.min(320, W - 16);
			int x = ((int) p.x).clamp(8, int.max(8, W - width - 8));
			this.popups.choice.show_choice(name, "", shown, true, false, int.max(H * 70 / 100, 160), width, x, 8);
			int y = ((int) p.y).clamp(8, int.max(8, H - this.popups.choice.anchored_est - 8));
			this.popups.choice.set_anchor_y(y);
		} else {
			int width = wide ? (W * 70 / 100).clamp(560, int.max(560, 900)) : 440;
			width = int.min(width, W - 24);
			this.popups.choice.show_choice(name, title, shown, filter, free, int.max(H * 55 / 100, 160), width);
		}
	}

	public void flush_state() {
		if (this.state != null) {
			if (this.get_width() > 0 && this.get_height() > 0 && !this.opts.full) {
				this.state.set_int("win-w", this.get_width());
				this.state.set_int("win-h", this.get_height());
			}
			this.state.flush();
		}
	}

	public void activate_cursor() {
		if (!this.opts.server) { this.launch_cursor(); return; }
		this.events.emit("accept", "enter");
	}

	// classic modes: a click or double click launches the item under the cursor
	public void launch_cursor() {
		var it = this.srv.cursor_item();
		if (it != null) this.items_cont.launch(it);
	}

	private void on_mouse_button(uint button, Gdk.ModifierType st, double x, double y) {
		if (this.awaiting || this.vs.kind != "items") return;
		string key = "mouse-%u".printf(button);
		if ((st & Gdk.ModifierType.CONTROL_MASK) != 0) key = "ctrl-" + key;
		if ((st & Gdk.ModifierType.ALT_MASK) != 0)     key = "alt-" + key;
		if (button == 2) {
			// a middle click acts on the item under the pointer
			for (var w = this.pick(x, y, Gtk.PickFlags.DEFAULT); w != null; w = w.get_parent()) {
				var row = w as RowWidget;
				if (row != null) {
					if (row.item != null) this.srv.cursor_to_item(row.item);
					break;
				}
			}
		}
		string? act = this.keys.bound_action(key);
		if (act != null) this.keys.run_action(act, key);
	}

	private void show_win() {
		// X11: what GTK3 did with set_keep_above() and set_position(), and
		// GTK4 left out. Before the window is mapped.
		((Gtk.Widget) this).realize.connect(() => {
			x11_prepare(this, this.opts.floating, this.geo.win_w, this.geo.win_h, this.geo.geometry());
		});

		if (this.opts.floating) {
			// Trick to hint tiling window managers (i3, sway, etc.) to
			// float this window rather than tile it: many of them decide
			// floating vs. tiled at map time based on whether the window
			// is resizable, so unresizable at the start and resizable once
			// it is mapped gets it treated as floating.
			this.resizable = false;
			this.map.connect(() => {
				GLib.Idle.add(() => {
					this.resizable = true;
					return false;
				});
			});
		}
		// --nofloating: the window maps as an ordinary resizable window and
		// tiling WMs tile it normally.
		this.present();
		if (this.opts.full) {
			this.fullscreen();
		}
	}
}

// X11 only, before the window is mapped: always on top, and centered on the
// monitor given. No-ops on other backends.
void x11_prepare(Gtk.Window win, bool floating, int w, int h, Gdk.Rectangle mon) {
	var surf = win.get_surface();
	if (!(surf is Gdk.X11.Surface)) return;
	unowned X.Display xd = ((Gdk.X11.Display) win.get_display()).get_xdisplay();
	var xid = x11_surface_xid(surf);

	if (floating) {
		// What a window manager reads before it maps the window: the type
		// decides whether a tiling one floats it (i3, bspwm and others
		// float dialogs and utility windows), the state keeps it on top
		// and out of the taskbar.
		X.Atom atom  = (X.Atom) 4; // XA_ATOM
		X.Atom wtype = xd.intern_atom("_NET_WM_WINDOW_TYPE", false);
		X.Atom dlg   = xd.intern_atom("_NET_WM_WINDOW_TYPE_DIALOG", false);
		X.Atom norm  = xd.intern_atom("_NET_WM_WINDOW_TYPE_NORMAL", false);
		x11_set_atoms(xd, xid, wtype, atom, { dlg, norm });

		X.Atom state = xd.intern_atom("_NET_WM_STATE", false);
		x11_set_atoms(xd, xid, state, atom, {
			xd.intern_atom("_NET_WM_STATE_ABOVE", false),
			xd.intern_atom("_NET_WM_STATE_SKIP_TASKBAR", false),
			xd.intern_atom("_NET_WM_STATE_SKIP_PAGER", false) });

		if (w > 0 && h > 0) {
			xd.move_window(xid, mon.x + (mon.width - w) / 2, mon.y + (mon.height - h) / 2);
		}
	}
	xd.flush();
}

void x11_set_atoms(X.Display xd, X.Window w, X.Atom prop, X.Atom type, X.Atom[] values) {
	uchar[] data = new uchar[sizeof(ulong) * values.length];
	for (int i = 0; i < values.length; i++) {
		ulong v = (ulong) values[i];
		Memory.copy((uint8*) data + i * sizeof(ulong), &v, sizeof(ulong));
	}
	xd.change_property(w, prop, type, 32, 0 /* replace */, data, values.length);
}
