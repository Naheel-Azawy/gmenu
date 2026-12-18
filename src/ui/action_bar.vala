// Action bar: tool buttons, toggles and menus; every press comes back as an event.
class ToolEntry {
	public string     id          = "";
	public string     kind        = "button"; // button, toggle, menu, sep
	public string     icon        = "";
	public string     label       = "";
	public string     menu        = "";
	public string     act         = "";       // a gmenu action to run instead of sending an event
	public bool       narrow_hide = false;    // hidden while the window is narrow
	public Gtk.Widget w;
}

class ActionBar : Gtk.Box {
	public signal void activated(string key);

	public  PathBar          path;
	private Gtk.Box          start_box;
	private Gtk.Box          end_box;
	private Gtk.Box          spacer;
	private Gtk.Box          extra_box;              // the window's own buttons (prompt, done, layout...)
	private Gtk.Stack        center;                 // the path bar, or the search box in its place
	private Gtk.ToggleButton search_btn;
	private Gtk.Widget?      search_w       = null;
	private bool             search_on      = false; // the search box is shown instead of the path
	private bool             search_enabled = true;
	private bool             chrome_off     = false; // only the search box, no tools or path
	public  signal void search_toggled(bool on);
	private Gee.HashMap<string, ToolEntry> tools   = new Gee.HashMap<string, ToolEntry>();
	private Gee.ArrayList<string>          order   = new Gee.ArrayList<string>();
	private bool                           blocked = false;

	// a menu button was pressed: the window builds and shows the menu
	public signal void menu_requested(string menu, Gtk.Widget button, bool grow_left);

	public ActionBar() {
		Object(orientation: Gtk.Orientation.HORIZONTAL, spacing: 6);
		this.set_property("name", "actionbar");
		this.hexpand = true;

		this.start_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 2);
		this.end_box   = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 2);
		this.spacer    = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 0);
		this.spacer.hexpand = true;

		this.path         = new PathBar();
		this.path.hexpand = true;
		this.path.visible = false;

		this.center                     = new Gtk.Stack();
		this.center.hexpand             = true;
		this.center.transition_type     = Gtk.StackTransitionType.CROSSFADE;
		this.center.transition_duration = 120;
		this.center.add_named(this.path, "path");
		this.search_btn = (Gtk.ToggleButton) this.make_button("toggle");
		this.search_btn.set_child(new Gtk.Image.from_icon_name("system-search-symbolic"));
		this.search_btn.set_tooltip_text("Filter this folder");
		this.search_btn.visible = false;
		this.search_btn.toggled.connect(() => {
			if (this.blocked) return;
			this.set_search_on(this.search_btn.active);
			this.search_toggled(this.search_btn.active);
		});
		this.extra_box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 2);
		this.append(this.start_box);
		this.append(this.center);
		this.append(this.spacer);
		this.append(this.search_btn);
		this.append(this.extra_box);
		this.append(this.end_box);
		this.visible = false;
	}

	// the search box takes the path bar's place; the bar keeps the room
	public void attach_search(Gtk.Widget w) {
		this.search_w = w;
		w.hexpand = true;
		this.center.add_named(w, "search");
		this.refresh_visible();
	}

	// the window's own buttons sit with the tools
	public void attach_extra(Gtk.Widget w) {
		this.extra_box.append(w);
	}

	public bool search_shown() {
		return this.search_w != null && this.search_enabled && this.show_search_now();
	}

	private bool show_search_now() {
		return !this.path.visible || this.search_on;
	}

	// the search box instead of the path (on), or the path back (off)
	public void set_search_on(bool on) {
		if (this.search_on == on) return;
		this.search_on = on;
		this.refresh_visible();
	}

	// a view without search (a text view) has no search box nor button
	public void set_search_enabled(bool on) {
		this.search_enabled = on;
		this.refresh_visible();
	}

	// only the search box and the window's buttons
	public void set_chrome_off(bool off) {
		this.chrome_off = off;
		this.refresh_visible();
	}

	private static bool any_visible(Gtk.Widget box) {
		for (var c = box.get_first_child(); c != null; c = c.get_next_sibling()) {
			if (c.visible) return true;
		}
		return false;
	}

	// a bar with nothing in it takes no room
	public void refresh_visible() {
		bool has_path   = this.path.visible && !this.chrome_off;
		bool has_search = this.search_w != null && this.search_enabled;

		this.start_box.visible = !this.chrome_off;
		this.end_box.visible   = !this.chrome_off;
		if (has_search) this.search_w.visible = true;
		this.center.visible = has_path || has_search;
		if (has_path && !(has_search && this.search_on)) {
			this.center.set_visible_child_name("path");
		} else if (has_search) {
			this.center.set_visible_child_name("search");
		}
		this.search_btn.visible = has_path && has_search;
		this.blocked = true;
		this.search_btn.active = has_search && has_path && this.search_on;
		this.blocked = false;
		this.spacer.visible = !this.center.visible;
		this.visible = (!this.chrome_off && this.tools.size > 0) || this.center.visible ||
			any_visible(this.extra_box);
	}

	private Gtk.Button make_button(string kind) {
		Gtk.Button b = kind == "toggle" ? (Gtk.Button) new Gtk.ToggleButton() : new Gtk.Button();
		b.add_css_class("flat");
		b.add_css_class("gmenu-tool");
		b.set_can_focus(false);
		return b;
	}

	private void refresh_content(ToolEntry t) {
		var b = t.w as Gtk.Button;
		if (b == null) return;
		string label = t.label;
		if (t.icon == "" && label == "") label = t.id;
		var box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 4);
		if (t.icon != "") box.append(new Gtk.Image.from_icon_name(t.icon));
		if (label != "") box.append(new Gtk.Label(label));
		if (t.kind == "menu") {
			var arrow = new Gtk.Image.from_icon_name("pan-down-symbolic");
			arrow.add_css_class("gmenu-arrow");
			box.append(arrow);
		}
		b.set_child(box);
	}

	private ToolEntry create(string id, string kind, string side) {
		var t = new ToolEntry();
		t.id = id;
		t.kind = kind;
		if (kind == "sep") {
			t.w = new Gtk.Separator(Gtk.Orientation.VERTICAL);
		} else {
			var b = this.make_button(kind);
			t.w = b;
			string key = id;
			if (kind == "toggle") {
				((Gtk.ToggleButton) b).toggled.connect(() => {
					if (!this.blocked) this.activated("tool:" + key);
				});
			} else if (kind == "menu") {
				b.clicked.connect(() => this.popup_menu(t));
			} else {
				b.clicked.connect(() => this.activated("tool:" + key));
			}
		}
		(side == "end" ? this.end_box : this.start_box).append(t.w);
		this.tools[id] = t;
		this.order.add(id);
		return t;
	}

	// `tool': create or update one element, by id; only the keys given change
	public void tool(Gee.HashMap<string, string> f) {
		if (!f.has_key("id")) return;
		string id = f["id"];
		var t = this.tools.has_key(id) ? this.tools[id] : null;
		if (t == null) {
			t = this.create(id, f.has_key("kind") ? f["kind"] : "button",
							f.has_key("side") ? f["side"] : "start");
		}
		if (f.has_key("icon"))  t.icon  = f["icon"];
		if (f.has_key("label")) t.label = f["label"];
		if (f.has_key("menu"))  t.menu  = f["menu"];
		if (f.has_key("do"))    t.act   = f["do"];
		if (f.has_key("narrow")) t.narrow_hide = f["narrow"] == "hide";
		if (f.has_key("tooltip")) t.w.set_tooltip_text(f["tooltip"] == "" ? null : f["tooltip"]);
		if (f.has_key("enabled")) t.w.set_sensitive(f["enabled"] != "false");
		if (f.has_key("active") && t.w is Gtk.ToggleButton) {
			this.blocked = true;
			((Gtk.ToggleButton) t.w).active = f["active"] == "true";
			this.blocked = false;
		}
		this.refresh_content(t);
		this.refresh_visible();
	}

	// the action of the tool an event key ("tool:ID") comes from, if it has one
	public string act_of(string key) {
		if (!key.has_prefix("tool:")) return "";
		string id = key[5:];
		return this.tools.has_key(id) ? this.tools[id].act : "";
	}

	// a narrow window: the tools marked narrow=hide step aside
	public void set_narrow(bool narrow) {
		foreach (var t in this.tools.values) {
			t.w.visible = !(narrow && t.narrow_hide);
		}
	}

	// toggles that stand for an action show whether it is on
	public void set_toggle_state(string act, bool on) {
		foreach (var t in this.tools.values) {
			if (t.act == act && t.w is Gtk.ToggleButton) {
				this.blocked = true;
				((Gtk.ToggleButton) t.w).active = on;
				this.blocked = false;
			}
		}
	}

	// the button of a menu tool
	public Gtk.Widget? menu_button(string menu) {
		foreach (var t in this.tools.values) {
			if (t.kind == "menu" && t.menu == menu) return t.w;
		}
		return null;
	}

	public void remove_tool(string id) {
		if (!this.tools.has_key(id)) return;
		var t = this.tools[id];
		t.w.unparent();
		this.tools.unset(id);
		this.order.remove(id);
		this.refresh_visible();
	}

	public void clear_tools() {
		foreach (var id in this.order.to_array()) this.remove_tool(id);
	}

	private void popup_menu(ToolEntry t) {
		// left of centre: the menu grows to the right
		bool left = t.w.get_parent() == this.start_box;
		this.menu_requested(t.menu, t.w, !left);
	}
}

