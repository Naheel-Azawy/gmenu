// Sidebar of sections and entries.
class SideBar : Gtk.Box {
	public signal void activated(string value);
	public signal void eject(string value);
	public signal void context(string value);
	public signal void dropped(string value, string mode, Gee.ArrayList<string> paths);

	private Gtk.ListBox                         list;
	private Gee.HashMap<string, Gtk.ListBoxRow> rows     = new Gee.HashMap<string, Gtk.ListBoxRow>();
	private bool                                sections = false;

	public SideBar() {
		Object(orientation: Gtk.Orientation.VERTICAL, spacing: 0);
		this.set_property("name", "sidebar");
		var sw = new Gtk.ScrolledWindow();
		sw.vexpand = true;
		sw.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
		this.append(sw);
		this.list = new Gtk.ListBox();
		this.list.set_selection_mode(Gtk.SelectionMode.SINGLE);
		this.list.activate_on_single_click = true;
		this.list.set_can_focus(false);
		this.list.add_css_class("gmenu-side");
		this.list.row_activated.connect((row) => {
			string? v = row.get_data<string>("value");
			if (v != null) this.activated(v);
		});
		sw.child = this.list;
		this.visible = false;
	}

	public bool is_empty() {
		return this.list.get_first_child() == null;
	}

	public void clear() {
		this.rows.clear();
		for (var c = this.list.get_first_child(); c != null; c = this.list.get_first_child()) {
			this.list.remove(c);
		}
		this.sections = false;
		this.last_section = "";
	}

	// value<TAB>label<TAB>icon<TAB>section<TAB>flags ("e": has an eject button).
	// A new section name puts a heading before the entry.
	private string last_section = "";
	public void add_line(string line) {
		var p = line.split("\t");

		string value   = p[0];
		string label   = p.length > 1 && p[1] != "" ? p[1] : value;
		string icon    = p.length > 2 ? p[2] : "";
		string section = p.length > 3 ? p[3] : "";
		string flags   = p.length > 4 ? p[4] : "";
		if (section != this.last_section || (!this.sections && section != "")) {
			this.last_section = section;
			if (section != "") {
				var h = new Gtk.Label(section);
				h.xalign = 0;
				h.add_css_class("side-section");
				var hr = new Gtk.ListBoxRow();
				hr.child = h;
				hr.add_css_class("side-head");
				hr.selectable = false;
				hr.activatable = false;
				hr.focusable = false;
				this.list.append(hr);
				this.sections = true;
			}
		}
		var box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);
		if (icon != "") box.append(new Gtk.Image.from_icon_name(icon));
		var l = new Gtk.Label(label);
		l.xalign = 0;
		l.hexpand = true;
		l.set_ellipsize(Pango.EllipsizeMode.END);
		box.append(l);
		if (flags.contains("e")) {
			var eb = new Gtk.Button.from_icon_name("media-eject-symbolic");
			eb.add_css_class("flat");
			eb.add_css_class("gmenu-eject");
			eb.set_can_focus(false);
			eb.set_tooltip_text("Eject");
			eb.clicked.connect(() => this.eject(value));
			box.append(eb);
		}
		var row = new Gtk.ListBoxRow();
		row.child = box;
		row.focusable = false;
		row.set_tooltip_text(value);
		row.set_data<string>("value", value);
		var rc = new Gtk.GestureClick();
		rc.button = 3;
		rc.pressed.connect((n, x, y) => this.context(value));
		row.add_controller(rc);
		Dnd.attach(row, null, (m, p) => this.dropped(value, m, p));
		this.list.append(row);
		this.rows[value] = row;
	}

	public void commit() {
		this.visible = !this.is_empty();
	}

	public void set_active(string value) {
		if (this.rows.has_key(value)) {
			this.list.select_row(this.rows[value]);
		} else {
			this.list.unselect_all();
		}
	}
}

