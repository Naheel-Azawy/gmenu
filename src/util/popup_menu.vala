// A list of entries in a popover: what GTK3 did with Gtk.Menu. Kept alive
// while it is shown.
class PopupMenu : Object {
	private static PopupMenu? shown = null;
	private Gtk.Widget             parent;
	private GLib.Menu              root    = new GLib.Menu();
	private GLib.Menu              section = new GLib.Menu();
	private GLib.SimpleActionGroup actions = new GLib.SimpleActionGroup();
	private Gtk.PopoverMenu?       pop     = null;
	private int                    n       = 0;

	public signal void closed();
	// an entry was chosen (before closed is emitted)
	public bool activated = false;

	public PopupMenu(Gtk.Widget parent) {
		this.parent = parent;
		this.root.append_section(null, this.section);
	}

	private void append_entry(string label, string name, string? icon_name, string? accel) {
		var mi = new GLib.MenuItem(label, "gm." + name);
		if (icon_name != null && icon_name != "") {
			mi.set_attribute_value("icon", new GLib.ThemedIcon(icon_name).serialize());
		}
		if (accel != null) mi.set_attribute_value("accel", new Variant.string(accel));
		this.section.append_item(mi);
	}

	// An entry. `icon' is accepted for callers that have a widget; menus
	// show `icon_name', the name of a themed icon, and `accel', the text of
	// the key that does the same.
	public void add(string label, owned VoidFunc fn, Gtk.Widget? icon = null,
					bool enabled = true, string? icon_name = null, string? accel = null) {
		string name = "a%d".printf(this.n++);
		var act = new GLib.SimpleAction(name, null);
		act.set_enabled(enabled);
		act.activate.connect(() => {
			this.activated = true;
			// after the popup has closed, so the action starts from a quiet window
			GLib.Idle.add(() => { fn(); return false; });
		});
		this.actions.add_action(act);
		this.append_entry(label, name, icon_name, accel);
	}

	// An entry with a check mark in front when `checked'
	public void add_check(string label, bool checked, owned VoidFunc fn,
						  bool enabled = true, string? accel = null) {
		string name = "a%d".printf(this.n++);
		var act = new GLib.SimpleAction.stateful(name, null, new Variant.boolean(checked));
		act.set_enabled(enabled);
		act.activate.connect(() => {
			this.activated = true;
			GLib.Idle.add(() => { fn(); return false; });
		});
		this.actions.add_action(act);
		this.append_entry(label, name, null, accel);
	}

	// a line between groups of entries
	public void add_separator() {
		if (this.section.get_n_items() == 0) return;
		this.section = new GLib.Menu();
		this.root.append_section(null, this.section);
	}

	private void build() {
		this.pop = new Gtk.PopoverMenu.from_model(this.root);
		this.pop.set_parent(this.parent);
		this.pop.has_arrow = false;
		this.pop.halign = Gtk.Align.START;
		this.pop.insert_action_group("gm", this.actions);
		this.pop.add_css_class("gmenu-popup");
		this.pop.closed.connect(() => {
			this.closed();
			GLib.Idle.add(() => {
				if (this.pop != null) this.pop.unparent();
				this.pop = null;
				if (shown == this) shown = null;
				return false;
			});
		});
	}

	public void popup_at(double x, double y) {
		shown = this;
		this.build();
		this.pop.set_pointing_to(Gdk.Rectangle() { x = (int) x, y = (int) y, width = 1, height = 1 });
		this.pop.popup();
		if (Environment.get_variable("GMENU_TREE") != null) {
			GLib.Timeout.add(300, () => { dump_tree(this.pop, 0); return false; });
		}
	}

	// below a widget, like a menu button's
	public void popup_below(bool grow_left = true) {
		shown = this;
		this.build();
		this.pop.position = Gtk.PositionType.BOTTOM;
		// a button at the right edge grows its menu to the left, so it stays in the window
		this.pop.halign = grow_left ? Gtk.Align.END : Gtk.Align.START;
		this.pop.popup();
	}
}
