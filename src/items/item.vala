using Gtk;
using Gdk;
using Pango;

class Item : Object {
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
	public string feed          = null;      // launching pushes this string back in as a new stdin line instead of printing/exec'ing; see input.vala's frag_push_line()
	public string redirect      = null;      // null (default) means stdout; "stdout"/"stderr", a file descriptor number, or a file path otherwise -- see ItemsContainer.write_output()
	public string desktop_file  = null;
	public string uninstall_cmd = "";
	public string value         = null;      // what --server mode reports for this item; null means `name'
	public string markup        = null;      // Pango markup of a name that came with ANSI colors

	public  int      i        = 0;
	public  GMenuWin win      = null;
	private string?  _name_lc = null;
	private string?  _exec_lc = null;
	// model engine (ModelList): the cursor row, and a selected (marked) one
	public  bool     is_cursor { get; set; default = false; }
	public  bool     marked    { get; set; default = false; }

	// An item made from a raw stdin line (--server mode's items-begin):
	// the line is the item, verbatim, with ANSI colors (ls --color) kept
	// for display but not for the name, search or reported value.
	public Item.raw(string line) {
		this("");
		this.set_ansi_name(line);
	}

	// --server views with a delimiter: the line is fields; one names the
	// item, one is what an event reports, and a search sees all of them
	public string[]?      fields      = null;
	public GLib.FileInfo? finfo       = null;
	public bool           finfo_tried = false;
	public string?        tip         = null; // the tooltip, once worked out

	public void apply_fields(string delim, int disp, int valf) {
		string line = this.name;
		string[] f = line.split(delim);
		this.fields = f;
		string shown = disp >= 1 && disp <= f.length ? f[disp - 1] : line;
		this.set_ansi_name(shown);
		if (valf != disp && valf >= 1 && valf <= f.length) {
			this.value = ansi_strip(f[valf - 1]);
		}
		this.exec = line.replace(delim, " ");
	}

	public void set_ansi_name(string line) {
		if (line.index_of_char(0x1b) >= 0) {
			this.name   = ansi_strip(line);
			this.markup = ansi_to_pango(line);
		} else {
			this.name = line;
		}
	}

	public string get_value() {
		return this.value != null ? this.value : this.name;
	}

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

		this.name     = elem.get_string_member_with_default("name",         "");
		this.exec     = elem.get_string_member_with_default("exec",         "");
		this.icon     = elem.get_string_member_with_default("icon",         "");
		this.icon_sz  = (int) elem.get_int_member_with_default("icon-size", 0);
		this.comment  = elem.get_string_member_with_default("comment",      "");
		this.selected = elem.get_string_member_with_default("selected",     "");
		this.terminal = elem.get_boolean_member_with_default("terminal",    false);
		this.id       = elem.get_string_member_with_default("id",           "");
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
			box_pack(box, img);
		}
		var lbl = new Gtk.Label.with_mnemonic(display_label ?? this.name);
		lbl.set_mnemonic_widget(btn);
		box_pack(box, lbl);
		btn.child = box;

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
	public void toolbar_menu_add(PopupMenu menu) {
		menu.add(this.name, () => this.win.items_cont.launch(this), this.toolbar_icon());
	}

	public void on_right_click(Gtk.Widget anchor, double x, double y) {
		bool old_stay = this.win.opts.stay;
		this.win.opts.stay = true;
		var menu = new PopupMenu(anchor);
		// the item's tooltip would sit on top of the menu
		anchor.has_tooltip = false;
		menu.closed.connect(() => {
			this.win.opts.stay = old_stay;
			anchor.has_tooltip = true;
		});

		menu.add("Desktop file location", () => locate_file(this.desktop_file));
		menu.add("Edit desktop file", () => edit(this.desktop_file, this.win.opts.editor));
		menu.add("Hide", () => dotdesktop_blacklist_add(this.name));

		if (this.uninstall_cmd == "") {
			this.uninstall_cmd = uninstall_cmd_of(this.desktop_file,
												   this.win.opts.pkg_query_cmd,
												   this.win.opts.pkg_uninstall_cmd);
		}
		if (this.uninstall_cmd != null) {
			menu.add_separator();
			menu.add("Uninstall", () => this.pkg_uninstall());
		}
		menu.popup_at(x, y);
	}

	private void pkg_uninstall() {
		this.win.popups.ask_confirm("Uninstall " + this.name + "?", "Uninstall", yes => {
			if (yes) {
				this.win.hide();
				string script = "echo " + this.uninstall_cmd + "; " +
					this.uninstall_cmd + "; " +
					"echo Press enter to close; read _";
				run_on_terminal("sh -c " + shell_quote(script));
				main_end();
			}
		});
	}

	// Every whitespace-separated word of the search must occur in the
	// name or exec (order doesn't matter). `toks' are already lower-case.
	public bool matches_all(string[] toks) {
		if (this._name_lc == null) {
			this._name_lc = this.name != null ? this.name.down() : "";
			this._exec_lc = this.exec != null ? this.exec.down() : "";
		}
		foreach (unowned string t in toks) {
			if (!this._name_lc.contains(t) && !this._exec_lc.contains(t)) {
				return false;
			}
		}
		return true;
	}

	public string tooltip_text() {
		string res = this.name;
		if (this.comment != null && this.comment.length > 0) {
			res += ": " + this.comment;
		}
		if (this.exec != null && this.exec.length > 0) {
			res += " (" + this.exec.strip() + ")";
		}
		return res;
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
