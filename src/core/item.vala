using Gtk;
using Gdk;
using Pango;

class Item {
    public string name;
    public string exec;
    public string icon;
    public int    icon_sz;
    public string comment;
    public string selected;
    public bool   terminal;
    public bool   confirm;
	public string id            = "";
	public string where         = "content"; // "content" (default) or "toolbar"
	public string feed          = null; // launching pushes this string back in as a new stdin line instead of printing/exec'ing; see dmenu.vala's frag_push_line()
	public string redirect      = null; // null (default) means stdout; "stdout"/"stderr", a file descriptor number, or a file path otherwise -- see ItemsContainer.write_output()
	public string desktop_file  = null;
	public string uninstall_cmd = "";

	public  int          i    = 0;
	public  GMenuWin     win  = null;
	private Gtk.EventBox _box = null;
	private Gtk.Label    _lbl = null;
	private bool         _flowbox_hooked = false;
	private string?      _name_lc = null;
	private string?      _exec_lc = null;

	private static Gdk.Cursor? pointer_cursor = null;

	public Item(string name="",
				string exec="",
				string icon="",
				string comment="",
				string selected="",
				bool   terminal=false,
				bool   confirm=false) {
		this.name     = name;
		this.exec     = exec;
		this.icon     = icon;
		this.icon_sz  = -1;
		this.comment  = comment;
		this.selected = selected;
		this.terminal = terminal;
		this.confirm  = confirm;
	}

	public Item.from_json(Json.Node node) {
		var elem = node.get_object();
		this.name     = elem.get_string_member_with_default("name",      "");
		this.exec     = elem.get_string_member_with_default("exec",      "");
		this.icon     = elem.get_string_member_with_default("icon",      "");
		this.icon_sz  = (int) elem.get_int_member_with_default("icon-size", 0);
		this.comment  = elem.get_string_member_with_default("comment",   "");
		this.selected = elem.get_string_member_with_default("selected",  "");
		this.terminal = elem.get_boolean_member_with_default("terminal", false);
		this.id       = elem.get_string_member_with_default("id",       "");
	}

	public Item.from_json_str(string json) {
		var parser = new Json.Parser();
		try {
			parser.load_from_data(json);
		} catch (Error e) {
			stderr.printf("Failed parsing JSON string\n");
		}
		this.from_json(parser.get_root());
	}

	/* This is left here in case needed later for debugging
	public string to_json() {
		Json.Builder builder = new Json.Builder();

		builder.begin_object();
		builder.set_member_name("name");
		builder.add_string_value(this.name);
		builder.set_member_name("exec");
		builder.add_string_value(this.exec);
		builder.set_member_name("icon");
		builder.add_string_value(this.icon);
		builder.set_member_name("comment");
		builder.add_string_value(this.comment);
		builder.set_member_name("selected");
		builder.add_string_value(this.selected);
		builder.set_member_name("terminal");
		builder.add_boolean_value(this.terminal);
		builder.end_object();

		Json.Generator generator = new Json.Generator();
		Json.Node root = builder.get_root();
		generator.set_root(root);
		return generator.to_data(null);
	} */

	public Gtk.EventBox box() {
		if (this._box != null) {
			return this._box;
		}

		var orien = this.win.opts.horiz ? Gtk.Orientation.HORIZONTAL:
			Gtk.Orientation.VERTICAL;

		var box = new Box(orien, 0);
		this._lbl = new Label(this.name);
		// Empty, fixed-size placeholder; the actual icon is filled in
		// asynchronously by win.icons (see icon_loader.vala)
		var img = this.win.opts.isize <= 0 ? null : this.app_image(
			this.icon, this.icon_sz > 0 ? this.icon_sz : this.win.opts.isize);

		this._lbl.set_ellipsize(Pango.EllipsizeMode.END);
		this._lbl.set_max_width_chars(this.win.opts.maxlbl);

		if (this.win.opts.horiz) {
			this._lbl.set_halign(Gtk.Align.START);
			if (img != null) {
				box.pack_start(img, false, false, 0);
			}
			box.pack_start(this._lbl, true, true, 10);
		} else {
			this._lbl.set_halign(Gtk.Align.CENTER);
            // box.set_size_request(this.win.opts.isize * 2, this.win.opts.isize * 2);
            if (img != null) {
                box.pack_start(img, true, true, 5);
			}
            box.pack_start(this._lbl, true, true, 5);
		}
		if (this.win.opts.center) {
			this._lbl.set_halign(Gtk.Align.CENTER);
			this._lbl.set_justify(Gtk.Justification.CENTER);
		}

		this._box = new Gtk.EventBox();
		this._box.add(box);
		this._box.enter_notify_event.connect(this.on_hover);
		if (this.selected != null && this.selected.length > 0) {
			// only an item with `selected' text has anything to update
			// when the selection changes; see hook_flowbox_selection()
			this._box.map.connect(this.hook_flowbox_selection);
		}

		// Single mode: a click launches, so a pointer (hand) cursor over
		// an item signals that, matching normal link/button conventions.
		// Multi mode: a click only selects, so the normal cursor stays --
		// nothing to set here, that's just not overriding it.
		if (!this.win.opts.multi) {
			this._box.realize.connect(() => {
				// one shared cursor object, not one per item
				if (pointer_cursor == null) {
					pointer_cursor = new Gdk.Cursor.from_name(
						this._box.get_display(), "pointer");
				}
				this._box.get_window().set_cursor(pointer_cursor);
			});
		}

		if (this.desktop_file != null) {
			this._box.button_press_event.connect (ev => {
				if (ev.type == EventType.BUTTON_PRESS && ev.button == 3) {
					this.on_right_click();
					return true;
				}
				return false;
			});
		}

		return this._box;
	}

	// The small icon toolbar_widget() and toolbar_menu_item() both use,
	// or null if this item has none.
	private Gtk.Image? toolbar_icon() {
		if (this.icon == "") return null;
		return this.app_image(this.icon, this.icon_sz > 0 ? this.icon_sz : 16, true);
	}

	// where=toolbar (GMenuWin.rebuild_toolbar()): a plain button with
	// the item's name and, if it has an icon, a small one next to it --
	// deliberately none of box()'s hover/selection/tooltip/right-click
	// machinery, since a toolbar button isn't part of the filtered,
	// navigable item list. Clicking it (or its Alt+letter mnemonic, if
	// display_label carries one -- see GMenuWin.assign_mnemonic()) goes
	// through the same launch() every other item uses, so
	// exec/terminal/confirm all behave identically; only the widget is
	// different.
	public Gtk.Button toolbar_widget(string? display_label = null) {
		var btn = new Gtk.Button();
		btn.set_property("name", "toolbaritem");

		var box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 5);
		var img = this.toolbar_icon();
		if (img != null) {
			box.pack_start(img, false, false, 0);
		}
		var lbl = new Gtk.Label.with_mnemonic(display_label ?? this.name);
		lbl.set_mnemonic_widget(btn);
		box.pack_start(lbl, false, false, 0);
		btn.add(box);

		btn.clicked.connect(() => this.win.items_cont.launch(this));
		return btn;
	}

	// Same item, once overflowed into the "More" button's menu
	// (GMenuWin.build_more_button()) -- the same icon+label layout as
	// toolbar_widget(), just as a MenuItem instead of a Button, so an
	// item looks the same whether it's currently a direct button or in
	// the overflow menu. No mnemonic here: arrow keys and Enter inside
	// an open Gtk.Menu are standard, built-in GTK keyboard navigation,
	// nothing extra to wire up.
	public Gtk.MenuItem toolbar_menu_item() {
		var mi = new Gtk.MenuItem();

		var box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 5);
		var img = this.toolbar_icon();
		if (img != null) {
			box.pack_start(img, false, false, 0);
		}
		box.pack_start(new Gtk.Label(this.name), false, false, 0);
		mi.add(box);

		mi.activate.connect(() => this.win.items_cont.launch(this));
		return mi;
	}

	private void on_right_click() {
		bool old_stay = this.win.opts.stay;
		this.win.opts.stay = true;
		Gtk.Menu menu = new Gtk.Menu();
		menu.deactivate.connect(() => this.win.opts.stay = old_stay);
		menu.attach_to_widget(this._box, null);

		Gtk.MenuItem menu_item;

		menu_item = new Gtk.MenuItem.with_label("Desktop file location");
		menu_item.activate.connect(ev => locate_file(this.desktop_file));
		menu.add(menu_item);

		menu_item = new Gtk.MenuItem.with_label("Edit desktop file");
		menu_item.activate.connect(ev => edit(this.desktop_file, this.win.opts.editor));
		menu.add(menu_item);

		menu_item = new Gtk.MenuItem.with_label("Hide");
		menu_item.activate.connect(ev => dotdesktop_blacklist_add(this.name));
		menu.add(menu_item);

		if (this.uninstall_cmd == "") {
			this.uninstall_cmd = uninstall_cmd_of(this.desktop_file,
												   this.win.opts.pkg_query_cmd,
												   this.win.opts.pkg_uninstall_cmd);
		}
		if (this.uninstall_cmd != null) {
			menu_item = new Gtk.MenuItem.with_label("Uninstall");
			menu_item.activate.connect(ev => this.pkg_uninstall());
			menu.add(menu_item);
		}

		menu.show_all();
		menu.popup_at_pointer(null);
	}

	private void pkg_uninstall() {
		this.win.hide();
		this.win.opts.stay = true;
		var yn_win = new GMenuWin();
		run_yesno(yn_win, "Uninstall " + this.name, yes => {
			if (yes) {
				string script = "echo " + this.uninstall_cmd + "; " +
					this.uninstall_cmd + "; " +
					"echo Press enter to close; read _";
				run_on_terminal("sh -c " + shell_quote(script));
			}
			main_end();
		});
	}

	// Search match against an already lower-cased phrase. The lower-cased
	// name and exec are computed once per item instead of on every
	// keystroke, for every item.
	public bool matches(string phrase_lc) {
		if (this._name_lc == null) {
			this._name_lc = this.name != null ? this.name.down() : "";
			this._exec_lc = this.exec != null ? this.exec.down() : "";
		}
		return this._name_lc.contains(phrase_lc) ||
			this._exec_lc.contains(phrase_lc);
	}

	private string tooltip_text() {
		string res = this.name;
		if (this.comment != null && this.comment.length > 0) {
			res += ": " + this.comment;
		}
		if (this.exec != null && this.exec.length > 0) {
			res += " (" + this.exec.strip() + ")";
		}
		return res;
	}

	private void update_lbl_text(FlowBoxChild flowboxchild) {
		if (flowboxchild.is_selected() &&
			this.selected != null && this.selected.length > 0) {
			this._lbl.set_text(this.name + "\n" + this.selected);
		} else {
			this._lbl.set_text(this.name);
		}
	}

	private void hook_flowbox_selection() {
		// update_lbl_text() only ever changes anything for an item that
		// has `selected' text; for every other item, a handler on
		// selected_children_changed would just be N pointless callbacks
		// per hover or arrow key press in a list of N items.
		if (this._flowbox_hooked ||
			this.selected == null || this.selected.length == 0) {
			return;
		}
		var flowboxchild = this._box.get_parent() as FlowBoxChild;
		if (flowboxchild == null) {
			return;
		}
		var flowbox = flowboxchild.get_parent() as FlowBox;
		if (flowbox == null) {
			return;
		}

		this._flowbox_hooked = true;
		flowbox.selected_children_changed.connect(() => {
			this.update_lbl_text(flowboxchild);
		});

		// set initial text in case the child is already selected
		this.update_lbl_text(flowboxchild);
	}

	private bool on_hover(Gtk.Widget self, Gdk.EventCrossing ev) {
		this.hook_flowbox_selection();

		if (this.win != null && this.win.items_cont != null) {
			if (this.win.cursor_x == -2 &&
				this.win.cursor_y == -2 &&
				this._box != null &&
				!this.win.opts.notooltip) {
				this._box.set_tooltip_text(this.tooltip_text());
			} else {
				int x, y;
				this.win.cursor_pos(out x, out y);
				if (x == this.win.cursor_x && y == this.win.cursor_y) {
					return true;
				}
				this.win.cursor_x = -2; // cursor moved
				this.win.cursor_y = -2;
			}
		}
		var flowboxchild = self.get_parent()         as FlowBoxChild;
		var flowbox      = flowboxchild.get_parent() as FlowBox;
		if (!this.win.opts.multi) {
			flowbox.select_child(flowboxchild);
		}
		return true;
	}

	// Returns immediately with an empty image of the final size; the
	// icon itself is loaded in the background and set on the image once
	// ready (IconLoader). Nothing here touches the disk or the icon theme.
	private Gtk.Image? app_image(string icon, int isize, bool urgent = false) {
		var img = new Gtk.Image();
		img.set_size_request(isize, isize);
		this.win.icons.request(img, icon, isize, urgent);
		return img;
	}
}
