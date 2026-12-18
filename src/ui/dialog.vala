// The dialog card: title, text, entry and buttons.
class DialogSpec {
	public string   id          = "";
	public string   title       = "";
	public string   text        = "";
	public bool     input       = false;
	public bool     password    = false;
	public string   value       = "";
	public string   select      = "all"; // "all", or "stem": the name without its extension
	public string   placeholder = "";
	public string   ok          = "OK";
	public string   cancel      = "Cancel";
	public string[] buttons     = {};    // instead of ok: one answer per button, "b1", "b2"...
	public bool     danger      = false;
	public bool     mono        = false; // the text in a fixed font, scrolled when long (a report)
	public bool     wide        = false;
}

class DialogLayer : Gtk.Box {
	// `key' is ok, cancel or bN (the Nth of `buttons', from 1); `text' what was typed
	public signal void answered(string id, string key, string text);

	public  bool               active      = false;
	private DialogSpec?        spec        = null;
	private Gtk.Box            card;
	private Gtk.Label          title_l;
	private Gtk.Label          text_l;
	private Gtk.ScrolledWindow text_sc;
	private Gtk.Entry          entry;
	private Gtk.Box            buttons;
	private Gtk.Button?        default_btn = null;

	public DialogLayer() {
		Object(orientation: Gtk.Orientation.VERTICAL, spacing: 0);
		this.add_css_class("gmenu-scrim");
		this.halign = Gtk.Align.FILL;
		this.valign = Gtk.Align.FILL;
		this.visible = false;

		this.card = new Gtk.Box(Gtk.Orientation.VERTICAL, 12);
		this.card.add_css_class("gmenu-dialog");
		this.card.halign = Gtk.Align.CENTER;
		this.card.valign = Gtk.Align.CENTER;
		this.card.vexpand = true;
		this.card.set_size_request(380, -1);

		this.title_l = new Gtk.Label("");
		this.title_l.add_css_class("dialog-title");
		this.title_l.xalign = 0;
		this.title_l.wrap = true;
		this.card.append(this.title_l);

		this.text_l = new Gtk.Label("");
		this.text_l.add_css_class("dialog-text");
		this.text_l.xalign = 0;
		this.text_l.wrap = true;
		this.text_l.wrap_mode = Pango.WrapMode.WORD_CHAR;
		this.text_l.max_width_chars = 60;
		this.text_l.selectable = false;
		this.text_sc = new Gtk.ScrolledWindow();
		this.text_sc.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
		this.text_sc.propagate_natural_height = true;
		this.text_sc.max_content_height = 380;
		this.text_sc.child = this.text_l;
		this.card.append(this.text_sc);

		this.entry = new Gtk.Entry();
		this.entry.activate.connect(() => this.finish(this.spec.buttons.length > 0 ? "b1" : "ok"));
		this.card.append(this.entry);

		this.buttons = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);
		this.buttons.halign = Gtk.Align.END;
		this.card.append(this.buttons);
		this.append(this.card);

		// a click on the scrim, outside the card, does nothing
		var click = new Gtk.GestureClick();
		click.pressed.connect((n, x, y) => {
			// only a click beside the card, not one on the card's buttons
			var w = this.pick(x, y, Gtk.PickFlags.DEFAULT);
			if (w != this) return;
			click.set_state(Gtk.EventSequenceState.CLAIMED);
			GLib.Idle.add(() => { this.refocus(); return false; });
		});
		this.add_controller(click);

		var keys = new Gtk.EventControllerKey();
		keys.propagation_phase = Gtk.PropagationPhase.CAPTURE;
		keys.key_pressed.connect((kv, kc, st) => {
			if (kv == Gdk.Key.Escape) {
				this.finish("cancel");
				return true;
			}
			return this.scroll_key(kv);
		});
		this.add_controller(keys);
	}

	// a long text (help, properties) scrolls with the keyboard
	private bool scroll_key(uint kv) {
		if (!this.text_sc.visible) return false;
		var a = this.text_sc.vadjustment;
		if (a.upper <= a.page_size) return false;
		double step = a.step_increment * 3;
		switch (kv) {
		case Gdk.Key.Down:      a.value = double.min(a.value + step, a.upper - a.page_size); break;
		case Gdk.Key.Up:        a.value = double.max(a.value - step, a.lower); break;
		case Gdk.Key.Page_Down: a.value = double.min(a.value + a.page_increment, a.upper - a.page_size); break;
		case Gdk.Key.Page_Up:   a.value = double.max(a.value - a.page_increment, a.lower); break;
		case Gdk.Key.Home:      if (this.spec != null && this.spec.input) return false; a.value = a.lower; break;
		case Gdk.Key.End:       if (this.spec != null && this.spec.input) return false; a.value = a.upper - a.page_size; break;
		default: return false;
		}
		return true;
	}

	private Gtk.Button make_button(string label, string key, bool suggested, bool destructive) {
		var b = new Gtk.Button.with_label(label);
		b.add_css_class("dialog-button");
		if (suggested)   b.add_css_class("suggested");
		if (destructive) b.add_css_class("destructive");
		b.clicked.connect(() => this.finish(key));
		this.buttons.append(b);
		return b;
	}

	public void show_dialog(DialogSpec s) {
		this.spec = s;
		this.title_l.set_text(s.title);
		this.title_l.visible = s.title != "";
		this.text_l.set_text(s.text);
		this.text_sc.visible = s.text != "";
		if (s.mono) this.text_l.add_css_class("mono"); else this.text_l.remove_css_class("mono");
		this.text_l.selectable = s.mono;
		this.text_l.max_width_chars = s.mono ? 90 : 60;
		this.card.set_size_request(s.wide || s.mono ? 640 : 380, -1);
		for (var c = this.buttons.get_first_child(); c != null; c = this.buttons.get_first_child()) {
			this.buttons.remove(c);
		}
		this.default_btn = null;
		if (s.buttons.length > 0) {
			if (s.cancel != "") make_button(s.cancel, "cancel", false, false);
			for (int i = 0; i < s.buttons.length; i++) {
				var b = make_button(s.buttons[i], "b%d".printf(i + 1), false, s.danger && i == 0);
				if (i == 0) this.default_btn = b;
			}
		} else {
			if (s.cancel != "") make_button(s.cancel, "cancel", false, false);
			this.default_btn = make_button(s.ok, "ok", !s.danger, s.danger);
		}

		this.entry.visible = s.input;
		if (s.input) {
			this.entry.visibility = !s.password;
			this.entry.placeholder_text = s.placeholder;
			this.entry.text = s.value;
		}
		this.active = true;
		this.visible = true;
		if (s.input) {
			this.entry.grab_focus();
			int end = -1;
			if (s.select == "stem") {
				int dot = s.value.last_index_of_char('.');
				if (dot > 0) end = s.value.char_count(dot);
			}
			this.entry.select_region(0, end);
		} else if (this.default_btn != null) {
			this.default_btn.grab_focus();
		}
	}

	// keyboard focus back into the dialog (after a click beside it)
	private void refocus() {
		if (!this.active) return;
		if (this.spec != null && this.spec.input) this.entry.grab_focus();
		else if (this.default_btn != null) this.default_btn.grab_focus();
	}

	// closes the dialog without an answer (the view it was for is gone)
	public void dismiss() {
		this.active = false;
		this.visible = false;
		this.spec = null;
	}

	private void finish(string key) {
		if (this.spec == null) return;
		string id = this.spec.id;
		string text = this.spec.input ? this.entry.text : "";
		this.dismiss();
		this.answered(id, key, text);
	}
}
