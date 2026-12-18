// Toasts, and the note shown when a list is empty.
class ToastLayer : Gtk.Box {
	public signal void action_clicked(string id);

	private Gtk.Label  lbl;
	private Gtk.Button act;
	private uint       timer = 0;
	private string     id    = "";

	public ToastLayer() {
		Object(orientation: Gtk.Orientation.HORIZONTAL, spacing: 10);
		this.add_css_class("gmenu-toast");
		this.halign = Gtk.Align.CENTER;
		this.valign = Gtk.Align.END;
		this.margin_bottom = 44;
		this.visible = false;
		this.lbl = new Gtk.Label("");
		this.lbl.set_ellipsize(Pango.EllipsizeMode.END);
		this.lbl.max_width_chars = 80;
		this.append(this.lbl);
		this.act = new Gtk.Button();
		this.act.add_css_class("flat");
		this.act.add_css_class("toast-action");
		this.act.clicked.connect(() => {
			string i = this.id;
			this.hide_toast();
			this.action_clicked(i);
		});
		this.append(this.act);
		var close = new Gtk.Button.from_icon_name("window-close-symbolic");
		close.add_css_class("flat");
		close.add_css_class("toast-action");
		close.clicked.connect(() => this.hide_toast());
		this.append(close);
	}

	public void show_toast(string text, string id, string action, int timeout_ms) {
		if (this.timer != 0) GLib.Source.remove(this.timer);
		this.timer = 0;
		this.id = id;
		this.lbl.set_text(text);
		this.act.set_label(action);
		this.act.visible = action != "";
		this.visible = true;
		if (timeout_ms > 0) {
			this.timer = GLib.Timeout.add(timeout_ms, () => {
				this.timer = 0;
				this.hide_toast();
				return false;
			});
		}
	}

	public void hide_toast() {
		if (this.timer != 0) GLib.Source.remove(this.timer);
		this.timer = 0;
		this.visible = false;
	}
}

// what the list says when there is nothing to show
class EmptyNote : Gtk.Box {
	private Gtk.Image img;
	private Gtk.Label lbl;

	public EmptyNote() {
		Object(orientation: Gtk.Orientation.VERTICAL, spacing: 10);
		this.add_css_class("gmenu-empty");
		this.halign = Gtk.Align.CENTER;
		this.valign = Gtk.Align.CENTER;
		this.can_target = false;
		this.visible = false;
		this.img = new Gtk.Image();
		this.img.pixel_size = 64;
		this.append(this.img);
		this.lbl = new Gtk.Label("");
		this.append(this.lbl);
	}

	public void show_note(string text, string icon) {
		this.lbl.set_text(text);
		this.img.visible = icon != "";
		if (icon != "") this.img.set_from_icon_name(icon);
		this.visible = text != "";
	}
}
