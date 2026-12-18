// Status bar: a left and a right text.
class StatusBar : Gtk.Box {
	private Gtk.Label left;
	private Gtk.Label right;

	public StatusBar() {
		Object(orientation: Gtk.Orientation.HORIZONTAL, spacing: 12);
		this.set_property("name", "statusbar");
		this.left = new Gtk.Label("");
		this.left.xalign = 0;
		this.left.hexpand = true;
		this.left.set_ellipsize(Pango.EllipsizeMode.END);
		this.right = new Gtk.Label("");
		this.right.xalign = 1;
		this.append(this.left);
		this.append(this.right);
		this.visible = false;
	}

	public void show_text(string l, string r) {
		this.left.set_text(l);
		this.right.set_text(r);
		this.visible = l != "" || r != "";
	}
}
