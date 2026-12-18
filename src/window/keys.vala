// Keyboard handling: typing, navigation, the --server key bindings and the actions they run.
class Keys {
	private GMenuWin win;

	public Keys(GMenuWin win) {
		this.win = win;
	}

	internal bool on_key(KeyEv ev) {
		// a question over the list has its own keys
		if (this.win.popups.dialog != null && this.win.popups.dialog.active) return false;
		// Both guarded the same way as search's own char/backspace
		// redirects below: only while an item, not the search box, has
		// focus -- typing space while actually typing a search query
		// must stay a literal space, and ctrl-a while in the entry
		// should still mean "select all text", not "select all items".
		// Also step aside, for space and enter specifically, whenever a
		// button currently has focus (a toolbar item, "More", or Done,
		// all reachable via F10/Tab/Alt+letter) -- otherwise this.win would
		// swallow the key before it ever reaches the button's own,
		// native space/enter-activates-me handling.
		if (this.win.opts.multi &&
			(this.win.search_entry == null || !this.win.search.entry_has_focus() ||
			 (this.win.srv.cursor_item() != null && this.win.search_entry.get_text() == "")) &&
			!(this.win.get_focus() is Gtk.Button) &&
			ev.keyval == Gdk.Key.space) {
			this.win.srv.toggle_cursor_mark();
			return true;

		} else if (this.win.opts.multi &&
				   (this.win.search_entry == null || !this.win.search.entry_has_focus()) &&
				   (ev.state & Gdk.ModifierType.CONTROL_MASK) != 0 &&
				   (ev.keyval == Gdk.Key.a || ev.keyval == Gdk.Key.A)) {
			this.win.srv.toggle_mark_all();
			return true;

		} else if (this.win.search_entry != null           &&
				   !this.win.search.entry_has_focus()        &&
				   (ev.state & Gdk.ModifierType.ALT_MASK) == 0 &&
				   ev.str != null && ev.str.length > 0 &&
				   search_char_allowed(ev.str[0])) {
			this.win.search_entry.text += ev.str;
			this.win.search_entry.grab_focus();
			this.win.search_entry.set_position(-1);
			return true;

		} else if (this.win.search_entry != null         &&
				   !this.win.search.entry_has_focus()      &&
				   (ev.state & Gdk.ModifierType.ALT_MASK) == 0 &&
				   this.win.search_entry.text.length > 0 &&
				   ev.keyval == Gdk.Key.BackSpace) {
			this.win.search_entry.text = this.win.search_entry.text[:-1];
			this.win.search_entry.grab_focus();
			this.win.search_entry.set_position(-1);
			return true;

		} else if (this.win.search_entry != null &&
				   !(this.win.get_focus() is Gtk.Button) &&
				   ev.keyval == Gdk.Key.Return) {
			var txt = this.win.search_entry.text;
			if (txt.has_prefix("$")) {
				system(txt[1:]);
				main_end();
			} else if (this.win.opts.multi) {
				this.win.items_cont.finish_multi();
			} else {
				Item i = this.win.srv.cursor_item();
				if (i != null) {
					this.win.items_cont.launch(i);
				} else if (txt != null && txt.length > 0) {
					this.win.items_cont.launch_first();
					// launch_first() -> launch() -> launch_now() already
					// exits on its own when an item existed to launch and
					// --oneshot is on; this.win covers the remaining case --
					// nothing matched, so launch_now() was never reached
					// -- while still respecting --nooneshot
					if (this.win.opts.oneshot) main_end();
				}
			}
			return true;

		} else if (ev.keyval == Gdk.Key.Escape) {
			if (this.win.search_entry != null &&
				this.win.search_entry.text.length > 0) {
				this.win.search_entry.text = "";
			} else {
				main_end();
			}
			return true;

		} else if (ev.keyval == Gdk.Key.F10) {
			// The conventional key for jumping keyboard focus to a
			// toolbar/menu bar (alongside each item's own Alt+letter
			// mnemonic, wired up in rebuild_toolbar()). Prompt/search
			// are skipped on purpose -- F10 targets the toolbar's own
			// actions, and the search box already has its own,
			// always-available path to focus (just start typing).
			for (var w = this.win.toolbar.toolbar_row.get_first_child(); w != null; w = w.get_next_sibling()) {
				if (w is Gtk.Button) {
					w.grab_focus();
					break;
				}
			}
			return true;

		} else if (ev.keyval == Gdk.Key.Right ||
				   ev.keyval == Gdk.Key.Left  ||
				   ev.keyval == Gdk.Key.Up    ||
				   ev.keyval == Gdk.Key.Down) {
			bool back = ev.keyval == Gdk.Key.Left || ev.keyval == Gdk.Key.Up;
			bool rows = ev.keyval == Gdk.Key.Up || ev.keyval == Gdk.Key.Down;
			this.win.srv.classic_move(back, rows);
			return true;
		} else if (ev.keyval == Gdk.Key.Page_Up || ev.keyval == Gdk.Key.Page_Down) {
			this.win.srv.cursor_rows(ev.keyval == Gdk.Key.Page_Down, this.win.srv.rows_per_page());
			return true;
		}

		return false;
	}

	internal bool on_key_server(KeyEv ev) {
		// a dialog has its own keys
		if (this.win.popups.dialog.active) return false;
		if (this.win.popups.choice != null && this.win.popups.choice.active) return false;
		if (this.win.awaiting) return true;

		// the path bar's entry takes its own keys
		if (this.win.abar != null && this.win.abar.path.editing()) return false;

		string? key = key_name(ev);
		if (this.win.vs.kind == "text") {
			if (ev.keyval == Gdk.Key.Return || ev.keyval == Gdk.Key.KP_Enter) {
				this.win.events.emit("accept", "enter");
				return true;
			}
			if (ev.keyval == Gdk.Key.Escape || ev.keyval == Gdk.Key.q) {
				this.win.events.emit("abort", "esc");
				return true;
			}
			return false; // scrolling is the text view's own
		}

		// the sidebar shown over the list of a narrow window: Escape closes it
		if (ev.keyval == Gdk.Key.Escape && this.win.panes.side_close()) return true;

		// the search box opened by its button, still empty: Escape closes it
		if (ev.keyval == Gdk.Key.Escape && this.win.abar != null && this.win.search_entry != null &&
			this.win.vs.path != "" && this.win.abar.search_shown() && this.win.search_entry.text == "") {
			this.win.search.show_search(false);
			return true;
		}

		string? bound = key != null ? this.bound_action(key) : null;
		if (bound != null) {
			if (this.run_action(bound, key)) return true;
		}

		// defaults a client need not bind: ctrl-l edits the path, f9 the sidebar
		if (key == "ctrl-l" && this.run_action("edit-path", key)) return true;
		if (key == "f9" && this.run_action("toggle-sidebar", key)) return true;
		if (key == "ctrl-plus" || key == "ctrl-equal") { this.win.layout.zoom(1); return true; }
		if (key == "ctrl-minus") { this.win.layout.zoom(-1); return true; }
		if (key == "ctrl-0")     { this.win.layout.zoom(0);  return true; }
		if ((ev.keyval == Gdk.Key.Menu || key == "shift-f10") &&
			this.run_action("context-menu", key)) return true;

		bool plain       = (ev.state & Gtk.accelerator_get_default_mod_mask()) == 0;
		bool grid        = this.win.layout.current_layout != "list";
		bool empty_query = this.win.search_entry == null || this.win.search_entry.text.length == 0;

		// typing with the search box hidden shows it, with the character in it
		if (this.win.search_entry != null && this.win.abar != null && !this.win.abar.search_shown() &&
			(ev.state & (Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.ALT_MASK)) == 0 &&
			ev.str != null && ev.str.length > 0 && ev.str != " " && ev.str.get_char(0).isprint()) {
			this.win.search_entry.text = ev.str;
			this.win.search.show_search(true);
			return true;
		}

		switch (ev.keyval) {
		case Gdk.Key.Return:
		case Gdk.Key.KP_Enter:
			this.win.events.emit("accept", "enter");
			return true;
		case Gdk.Key.Escape:
			this.win.events.emit("abort", "esc");
			return true;
		case Gdk.Key.Up:
			if (plain) { this.win.srv.cursor_rows(false); return true; }
			break;
		case Gdk.Key.Down:
			if (plain) { this.win.srv.cursor_rows(true); return true; }
			break;
		case Gdk.Key.Page_Up:
			this.win.srv.cursor_rows(false, this.win.srv.rows_per_page());
			return true;
		case Gdk.Key.Page_Down:
			this.win.srv.cursor_rows(true, this.win.srv.rows_per_page());
			return true;
		case Gdk.Key.Left:
			if (plain && grid && empty_query) { this.win.srv.cursor_step(-1); return true; }
			break;
		case Gdk.Key.Right:
			if (plain && grid && empty_query) { this.win.srv.cursor_step(1); return true; }
			break;
		default:
			break;
		}
		return false;
	}

	// One bound action; true if the key was consumed
	internal bool run_action(string action, string key) {
		switch (action) {
		case "emit":      this.win.events.emit("key", key); break;
		case "accept":    this.win.events.emit("accept", key); break;
		case "abort":     this.win.events.emit("abort", key); break;
		case "first":     this.win.srv.cursor_first(); break;
		case "last":      this.win.srv.cursor_last(); break;
		case "up":        this.win.srv.cursor_rows(false); break;
		case "down":      this.win.srv.cursor_rows(true); break;
		case "toggle":    this.win.srv.toggle_cursor_mark(); break;
		case "toggle+up":
			this.win.srv.toggle_cursor_mark();
			this.win.srv.cursor_rows(false);
			break;
		case "toggle+down":
			this.win.srv.toggle_cursor_mark();
			this.win.srv.cursor_rows(true);
			break;
		case "select-all":      this.win.srv.mark_all_shown(); break;
		case "clear-selection": this.win.srv.clear_marks(); break;
		case "preview-up":      this.win.preview_pane.scroll(false); break;
		case "preview-down":    this.win.preview_pane.scroll(true); break;
		case "toggle-layout":   this.win.layout.toggle_layout(); break;
		case "layout-grid":     this.win.layout.set_layout("grid"); break;
		case "layout-list":     this.win.layout.set_layout("list"); break;
		case "layout-detail":   this.win.layout.set_layout("detail"); break;
		case "zoom-in":         this.win.layout.zoom(1); break;
		case "zoom-out":        this.win.layout.zoom(-1); break;
		case "zoom-reset":      this.win.layout.zoom(0); break;
		case "sort-reverse":    this.win.srv.details.sort_reverse(); break;
		case "focus-search":    this.win.search.focus_search(); break;
		case "context-menu":
			this.win.srv.rows.cursor_context();
			break;
		case "edit-path":
			this.win.search.edit_path();
			break;
		case "toggle-sidebar":
			this.win.panes.side_toggle();
			break;
		case "toggle-preview":
			if (this.win.vs.preview == "") break;
			this.win.panes.pv_pref = this.win.preview_pane.visible ? -1 : 1;
			this.win.panes.update_panes();
			break;
		case "clear-query":
			this.win.search_entry.text = "";
			break;
		default:
			if (action.has_prefix("menu:")) {
				this.win.popups.open_tool_menu(action[5:]);
				break;
			}
			if (action.has_prefix("sort:")) {
				this.win.srv.details.sort_by(action[5:]);
				break;
			}
			return false;
		}
		return true;
	}

	// fzf's names for a key: ctrl-x, alt-up, shift-down, f5, enter, esc...
	internal static string? key_name(KeyEv ev) {
		uint kv = Gdk.keyval_to_lower(ev.keyval);
		string name;
		switch (kv) {
		case Gdk.Key.Return:
		case Gdk.Key.KP_Enter:
		case Gdk.Key.ISO_Enter:   name = "enter";     break;
		case Gdk.Key.Escape:      name = "esc";       break;
		case Gdk.Key.Delete:      name = "del";       break;
		case Gdk.Key.BackSpace:   name = "bspace";    break;
		case Gdk.Key.Tab:         name = "tab";       break;
		case Gdk.Key.ISO_Left_Tab: name = "btab";     break;
		case Gdk.Key.Up:          name = "up";        break;
		case Gdk.Key.Down:        name = "down";      break;
		case Gdk.Key.Left:        name = "left";      break;
		case Gdk.Key.Right:       name = "right";     break;
		case Gdk.Key.Page_Up:     name = "page-up";   break;
		case Gdk.Key.Page_Down:   name = "page-down"; break;
		case Gdk.Key.Home:        name = "home";      break;
		case Gdk.Key.End:         name = "end";       break;
		case Gdk.Key.Insert:      name = "insert";    break;
		case Gdk.Key.space:       name = "space";     break;
		default:
			if (kv >= Gdk.Key.F1 && kv <= Gdk.Key.F12) {
				name = "f%u".printf(kv - Gdk.Key.F1 + 1);
			} else {
				string? n = Gdk.keyval_name(kv);
				if (n == null || n.length == 0) return null;
				name = n.down();
			}
			break;
		}
		var m = ev.state & Gtk.accelerator_get_default_mod_mask();
		string pre = "";
		if ((m & Gdk.ModifierType.CONTROL_MASK) != 0) pre += "ctrl-";
		if ((m & Gdk.ModifierType.ALT_MASK) != 0)    pre += "alt-";
		// shift only means something for the named keys; for letters it
		// is already in the keyval
		if ((m & Gdk.ModifierType.SHIFT_MASK) != 0 && name.length > 1 && name != "btab") {
			pre += "shift-";
		}
		return pre + name;
	}

	internal static bool search_char_allowed(char target) {
		string ok = "qwertyuiopasdfghjklzxcvbnm1234567890 $";
		for (int i = 0; i < ok.length; ++i) {
			if (target == ok[i]) {
				return true;
			}
		}
		return false;
	}

	internal string? bound_action(string key) {
		if (this.win.vs.bindset != "" && this.win.vs.sets.has_key(this.win.vs.bindset)) {
			string? a = this.pick_bind(this.win.vs.sets[this.win.vs.bindset], key);
			if (a != null) return a;
		}
		return this.pick_bind(this.win.vs.binds, key);
	}

	internal string? pick_bind(Gee.HashMap<string, Gee.ArrayList<BindEntry>> table, string key) {
		if (!table.has_key(key)) return null;
		Gee.ArrayList<Item>? targets = null;
		foreach (var b in table[key]) {
			if (b.when != "") {
				if (targets == null) targets = this.win.srv.target_items();
				if (!when_holds(b.when, targets, this.win.vs.base_dir, this.win.layout.effective_layout())) continue;
			}
			return b.action;
		}
		return null;
	}

	// One key can have several bindings with different `when' conditions;
	// the first one that holds runs. Binding the same key and condition
	// again replaces it.
	internal void view_bind(string key, string action, string bindset = "", string when = "") {
		this.win.queue.run_ui(() => {
			var table = this.win.vs.binds;
			if (bindset != "") {
				if (!this.win.vs.sets.has_key(bindset)) {
					this.win.vs.sets[bindset] = new Gee.HashMap<string, Gee.ArrayList<BindEntry>>();
				}
				table = this.win.vs.sets[bindset];
			}
			string k = key.down();
			if (!table.has_key(k)) table[k] = new Gee.ArrayList<BindEntry>();
			var list = table[k];
			bool done = false;
			foreach (var b in list) {
				if (b.when == when) { b.action = action; done = true; }
			}
			if (!done) list.add(new BindEntry(when, action));
			return false;
		});
	}

	// Named sets of keys: the active one's keys win, the default set
	// (bound without a name) covers the rest
	internal void use_binds(string bindset) {
		this.win.queue.run_ui(() => {
			this.win.vs.bindset = bindset;
			return false;
		});
	}

	internal void view_unbind_all() {
		this.win.queue.run_ui(() => {
			this.win.vs.binds.clear();
			this.win.vs.sets.clear();
			return false;
		});
	}
}
