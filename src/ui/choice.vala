// A list to choose from, optionally with a filter or a free text entry.
// A list to choose from, over the view: a card with a filter and the
// entries of a menu. One click (or Enter) chooses, Esc leaves. The answer is
// an event too, "menu:ID" (see MenuSet), "menu-cancel:NAME", or, with `free',
// "menu-text:NAME" for what was typed when nothing matches.
class ChoiceLayer : Gtk.Box {
	public signal void chosen(string name, MenuEntry e);
	public signal void typed(string name, string text);
	public signal void cancelled(string name);

	public  bool                     active       = false;
	private string                   cname        = "";
	private bool                     free         = false;
	private Gtk.Box                  card;
	private Gtk.Label                title_l;
	private Gtk.Entry                entry;
	private Gtk.ScrolledWindow       sc;
	private Gtk.ListBox              list;
	private Gee.ArrayList<MenuEntry> entries      = new Gee.ArrayList<MenuEntry>();
	public  int                      anchored_est = 0;
	public  bool                     silent       = false; // leaving without a choice is not an event (a context menu)

	public ChoiceLayer() {
		Object(orientation: Gtk.Orientation.VERTICAL, spacing: 0);
		this.add_css_class("gmenu-scrim");
		this.halign = Gtk.Align.FILL;
		this.valign = Gtk.Align.FILL;
		this.visible = false;

		this.card = new Gtk.Box(Gtk.Orientation.VERTICAL, 8);
		this.card.add_css_class("gmenu-dialog");
		this.card.add_css_class("gmenu-choice");
		this.card.halign = Gtk.Align.CENTER;
		this.card.valign = Gtk.Align.CENTER;
		this.card.vexpand = true;
		this.card.set_size_request(440, -1);

		this.title_l = new Gtk.Label("");
		this.title_l.add_css_class("dialog-title");
		this.title_l.xalign = 0;
		this.card.append(this.title_l);

		this.entry = new Gtk.Entry();
		this.entry.placeholder_text = "Type to filter";
		this.entry.primary_icon_name = "edit-find-symbolic";
		this.entry.changed.connect(this.refilter);
		this.entry.activate.connect(this.accept);
		this.card.append(this.entry);

		this.sc = new Gtk.ScrolledWindow();
		this.sc.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
		this.sc.propagate_natural_height = true;
		this.list = new Gtk.ListBox();
		this.list.add_css_class("gmenu-choice-list");
		this.list.set_selection_mode(Gtk.SelectionMode.SINGLE);
		this.list.activate_on_single_click = true;
		this.list.set_can_focus(false);
		this.list.row_activated.connect((row) => this.choose_row(row));
		this.sc.child = this.list;
		this.card.append(this.sc);
		this.append(this.card);

		// a click beside the card leaves
		var click = new Gtk.GestureClick();
		click.pressed.connect((n, x, y) => {
			var w = this.pick_widget(x, y);
			if (w == this) {
				click.set_state(Gtk.EventSequenceState.CLAIMED);
				this.finish_cancel();
			}
		});
		this.add_controller(click);

		var keys = new Gtk.EventControllerKey();
		keys.propagation_phase = Gtk.PropagationPhase.CAPTURE;
		keys.key_pressed.connect((kv, kc, st) => {
			switch (kv) {
			case Gdk.Key.Escape:
				this.finish_cancel();
				return true;
			case Gdk.Key.Down:
				this.move(1);
				return true;
			case Gdk.Key.Up:
				this.move(-1);
				return true;
			case Gdk.Key.Page_Down:
				this.move(8);
				return true;
			case Gdk.Key.Page_Up:
				this.move(-8);
				return true;
			default:
				return false;
			}
		});
		this.add_controller(keys);
	}

	private Gtk.Widget? pick_widget(double x, double y) {
		return this.pick(x, y, Gtk.PickFlags.DEFAULT);
	}

	private void finish_cancel() {
		if (!this.active) return;
		string n = this.cname;
		this.dismiss();
		if (!this.silent) this.cancelled(n);
	}

	public void dismiss() {
		this.active = false;
		this.visible = false;
	}

	private bool row_matches(Gtk.ListBoxRow row, string[] toks) {
		string? l = row.get_data<string>("label");
		// a line between groups only shows while nothing is typed
		if (l == null) return toks.length == 0;
		string lc = l.down();
		foreach (var t in toks) if (!lc.contains(t)) return false;
		return true;
	}

	private void refilter() {
		string[] toks = {};
		foreach (var t in this.entry.text.down().split(" ")) if (t != "") toks += t;
		Gtk.ListBoxRow? first = null;
		for (var c = this.list.get_first_child(); c != null; c = c.get_next_sibling()) {
			var row = (Gtk.ListBoxRow) c;
			bool m = row_matches(row, toks);
			row.visible = m;
			if (m && first == null) first = row;
		}
		if (first != null) this.list.select_row(first); else this.list.unselect_all();
	}

	public void set_anchor_y(int y) { this.card.margin_top = y; }

	// "ctrl-x" -> "Ctrl+X"
	private static string key_label(string key) {
		var parts = key.split("-");
		var sb = new StringBuilder();
		for (int i = 0; i < parts.length; i++) {
			string p = parts[i];
			if (p == "") continue;
			if (sb.len > 0) sb.append_c('+');
			sb.append(p.length == 1 ? p.up() : p[0:1].up() + p[1:]);
		}
		return sb.str;
	}

	private void move(int d) {
		var cur = this.list.get_selected_row();
		var vis = new Gee.ArrayList<Gtk.ListBoxRow>();
		for (var c = this.list.get_first_child(); c != null; c = c.get_next_sibling()) {
			if (c.visible && ((Gtk.ListBoxRow) c).selectable) vis.add((Gtk.ListBoxRow) c);
		}
		if (vis.size == 0) return;
		int i = cur != null ? vis.index_of(cur) : -1;
		i = (i + d).clamp(0, vis.size - 1);
		if (i < 0) i = 0;
		this.list.select_row(vis[i]);
		// keep it in view
		var row = vis[i];
		GLib.Idle.add(() => {
			Graphene.Point p;
			if (row.compute_point(this.list, Graphene.Point.zero(), out p)) {
				var adj = this.sc.vadjustment;
				double top = p.y, bot = p.y + row.get_height();
				if (top < adj.value) adj.value = top;
				else if (bot > adj.value + adj.page_size) adj.value = bot - adj.page_size;
			}
			return false;
		});
	}

	private void accept() {
		var row = this.list.get_selected_row();
		if (row != null && row.visible) { this.choose_row(row); return; }
		if (this.free && this.entry.text != "") {
			string n = this.cname, t = this.entry.text;
			this.dismiss();
			this.typed(n, t);
		}
	}

	private void choose_row(Gtk.ListBoxRow row) {
		if (!row.selectable) return;
		int i = row.get_data<int>("idx");
		if (i < 0 || i >= this.entries.size) return;
		string n = this.cname;
		var e = this.entries[i];
		this.dismiss();
		this.chosen(n, e);
	}

	// `anchor_x' >= 0: the card sits at that point (a context menu), else it
	// is centred
	public void show_choice(string name, string title, Gee.ArrayList<MenuEntry> items,
							bool filter, bool free, int max_h, int width,
							int anchor_x = -1, int anchor_y = -1) {
		this.cname = name;
		this.free = free;
		this.entries = items;
		this.title_l.set_text(title);
		this.title_l.visible = title != "";
		for (var c = this.list.get_first_child(); c != null; c = this.list.get_first_child()) {
			this.list.remove(c);
		}
		int i = 0;
		bool any_check = false;
		foreach (var e in items) if (e.checked) any_check = true;
		foreach (var e in items) {
			if (e.sep) {
				var srow = new Gtk.ListBoxRow();
				srow.selectable = false;
				srow.activatable = false;
				srow.child = new Gtk.Separator(Gtk.Orientation.HORIZONTAL);
				srow.add_css_class("choice-sep");
				this.list.append(srow);
				i++;
				continue;
			}
			var row = new Gtk.ListBoxRow();
			row.add_css_class("choice-row");
			var box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 12);
			if (any_check) {
				var ck = new Gtk.Image.from_icon_name("object-select-symbolic");
				ck.opacity = e.checked ? 1.0 : 0.0;
				box.append(ck);
			}
			var l = new Gtk.Label(e.label);
			l.xalign = 0;
			l.hexpand = true;
			l.ellipsize = Pango.EllipsizeMode.END;
			box.append(l);
			if (e.key != "") {
				var k = new Gtk.Label(key_label(e.key));
				k.add_css_class("choice-key");
				box.append(k);
			}
			row.child = box;
			row.set_data<string>("label", e.label);
			row.set_data<int>("idx", i++);
			row.set_sensitive(e.enabled);
			this.list.append(row);
		}
		this.entry.text = "";
		this.entry.visible = filter || free;
		this.entry.placeholder_text = free ? "Type to filter, or enter a path" : "Type to filter";

		// the card keeps its height while the filter narrows the list
		// (GTK refuses a max below the current min: reset the min first)
		this.sc.min_content_height = -1;
		this.sc.max_content_height = max_h;
		int nat = 0, min = 0;
		this.list.measure(Gtk.Orientation.VERTICAL, 440, out min, out nat, null, null);
		this.sc.min_content_height = int.max(int.min(nat, max_h), 96);
		this.card.set_size_request(width, -1);
		if (anchor_x >= 0) {
			this.add_css_class("clear");
			this.card.halign = Gtk.Align.START;
			this.card.valign = Gtk.Align.START;
			this.card.vexpand = false;
			int est = int.min(nat, max_h) + (title != "" ? 28 : 0) + 76;
			this.card.margin_start = anchor_x;
			this.card.margin_top = anchor_y;
			this.anchored_est = est;
		} else {
			this.remove_css_class("clear");
			this.card.halign = Gtk.Align.CENTER;
			this.card.valign = Gtk.Align.CENTER;
			this.card.vexpand = true;
			this.card.margin_start = 0;
			this.card.margin_top = 0;
		}

		this.active = true;
		this.visible = true;
		for (var c = this.list.get_first_child(); c != null; c = c.get_next_sibling()) {
			if (((Gtk.ListBoxRow) c).selectable) { this.list.select_row((Gtk.ListBoxRow) c); break; }
		}
		this.entry.grab_focus();
	}
}
