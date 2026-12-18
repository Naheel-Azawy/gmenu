// The row of toolbar items (where=toolbar) and its More menu.
class Toolbar {
	private GMenuWin win;

	public Toolbar(GMenuWin win) {
		this.win = win;
	}

	// where=toolbar items live here instead, next to the search box --
	// see push_toolbar_item()/rebuild_toolbar(). Not flowbox children,
	// so they're outside `items'/id_index entirely (child2item() relies
	// on flowbox child index lining up with `items', which doesn't apply
	// here) and get their own small, parallel handling: toolbar_items is
	// the ordered source of truth (push order; replace-by-id swaps an
	// entry in place, delete removes one), rebuilt into up to
	// opts.maxtoolbar visible buttons plus, if there are more than that,
	// one "More" button whose menu holds the rest -- see
	// rebuild_toolbar(). toolbar_packed is just the currently-displayed
	// widgets, so rebuild_toolbar() can remove exactly those (and
	// nothing else -- prompt/search/done also live in toolbar_row)
	// before repacking. Nothing here keeps the Items themselves alive
	// except toolbar_items: a content item has `items' for that, a
	// toolbar item has no equivalent, and a dangling one segfaulted when
	// its button was actually clicked (confirmed with gdb).
	internal Gtk.Box? toolbar_row = null;

	internal Gee.ArrayList<Item>       toolbar_items  = new Gee.ArrayList<Item>();

	internal Gee.ArrayList<Gtk.Widget> toolbar_packed = new Gee.ArrayList<Gtk.Widget>();

	// where=toolbar (input.vala's frag_apply_item()). A non-empty id
	// already present replaces that item in place (same position in
	// toolbar_items, so the same visible-vs-overflow slot after
	// rebuilding) instead of adding a new one -- mirroring push_real()'s
	// id-based replace for content items, just against the toolbar's
	// own, separate list.
	internal void push_toolbar_item(Item item) {
		item.win = this.win;

		if (item.id != "") {
			for (int i = 0; i < this.toolbar_items.size; i++) {
				if (this.toolbar_items[i].id == item.id) {
					this.toolbar_items[i] = item;
					this.rebuild_toolbar();
					return;
				}
			}
		}

		this.toolbar_items.add(item);
		this.rebuild_toolbar();
	}

	// Picks the first letter of `name' (case-insensitively) not already
	// in `used', for the typical Alt+letter convention for
	// keyboard-accessible toolbar/menu actions. Returns it lowercased,
	// or null if every letter is already taken. `escaped' is `name'
	// with any literal underscore doubled first (GTK's own convention
	// for one, so it isn't itself mistaken for a mnemonic marker) and,
	// if a letter was found, a single `_' inserted before it -- for a
	// widget that shows the label itself (Gtk.Label.with_mnemonic()
	// renders that underlined and wires up Alt+letter on its own).
	// A widget with no visible label of its own (the icon-only More
	// button) instead uses the returned letter directly with
	// Gdk.keyval_from_name() and Gtk.Window.add_mnemonic().
	internal static string? assign_mnemonic(string name, Gee.HashSet<string> used, out string escaped) {
		string esc = name.replace("_", "__");
		for (int i = 0; i < esc.length; i++) {
			unichar c = esc[i];
			if (!c.isalnum()) continue;
			string lower = c.tolower().to_string();
			if (used.contains(lower)) continue;
			used.add(lower);
			escaped = esc[:i] + "_" + esc[i:];
			return lower;
		}
		escaped = esc;
		return null;
	}

	// Rebuilds the toolbar's item buttons from scratch out of
	// toolbar_items, the ordered source of truth -- simplest way to keep
	// the visible-vs-overflow split, and every mnemonic letter, correct
	// and collision-free after any push/replace/delete, given how few
	// toolbar items there typically are. The first opts.maxtoolbar
	// become direct buttons; the rest, if any, go into one "More"
	// button's menu. Only removes toolbar_packed's own widgets --
	// prompt/search/done also live in toolbar_row, untouched here.
	internal void rebuild_toolbar() {
		foreach (var w in this.toolbar_packed) {
			this.toolbar_row.remove(w);
		}
		this.toolbar_packed.clear();

		int max = this.win.opts.maxtoolbar;
		int visible = (max < 0 || this.toolbar_items.size <= max)
			? this.toolbar_items.size : max;

		var used_mnemonics = new Gee.HashSet<string>();
		for (int i = 0; i < visible; i++) {
			string escaped;
			assign_mnemonic(this.toolbar_items[i].name, used_mnemonics, out escaped);
			var btn = this.toolbar_items[i].toolbar_widget(escaped);
			box_pack(this.toolbar_row, btn);
			this.toolbar_packed.add(btn);
		}

		if (visible < this.toolbar_items.size) {
			string escaped;
			string? letter = assign_mnemonic("More", used_mnemonics, out escaped);
			var more_btn = this.build_more_button(visible, letter);
			box_pack(this.toolbar_row, more_btn);
			this.toolbar_packed.add(more_btn);
		}

	}

	// The overflow button for toolbar_items[overflow_start:] -- icon
	// only (no label to keep it compact; "More" still reaches it as its
	// tooltip and accessible name), opening a plain popup Gtk.Menu, one
	// icon+label MenuItem per overflow item (Item.toolbar_menu_item()),
	// on click. Still keyboard-reachable three ways: Tab/F10 to focus it
	// then Enter/Space (standard button activation), or its own
	// Alt+letter mnemonic -- registered directly via add_mnemonic()
	// since, with no visible label here, there's no text to underline
	// the way toolbar_widget()'s Gtk.Label.with_mnemonic() does. Arrow
	// keys and Enter inside the open menu are standard GTK behavior,
	// nothing extra needed for those.
	internal Gtk.Button build_more_button(int overflow_start, string? mnemonic_letter) {
		var btn = new Gtk.Button();
		btn.set_property("name", "moretoolbar");
		btn.set_tooltip_text("More");
		var icon = new Gtk.Image.from_icon_name("view-more-symbolic");
		btn.child = icon;

		if (mnemonic_letter != null) {
			uint keyval = Gdk.keyval_from_name(mnemonic_letter);
			if (keyval != 0) {
				var sc = new Gtk.ShortcutController();
				sc.add_shortcut(new Gtk.Shortcut(
					new Gtk.KeyvalTrigger(keyval, Gdk.ModifierType.ALT_MASK),
					new Gtk.CallbackAction((w, a) => {
						btn.activate();
						return true;
					})));
				((Gtk.Widget) this.win).add_controller(sc);
			}
		}

		btn.clicked.connect(() => {
			// an open popup takes the focus: it must not count as losing it
			bool old_stay = this.win.opts.stay;
			this.win.opts.stay = true;
			var menu = new PopupMenu(btn);
			menu.closed.connect(() => this.win.opts.stay = old_stay);
			for (int i = overflow_start; i < this.toolbar_items.size; i++) {
				this.toolbar_items[i].toolbar_menu_add(menu);
			}
			menu.popup_below();
		});
		return btn;
	}
}
