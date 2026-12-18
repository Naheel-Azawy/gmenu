// The search box and the path entry: showing, hiding, focus.
class Search {
	private GMenuWin win;

	public Search(GMenuWin win) {
		this.win = win;
	}

	internal void on_search_change(Gtk.Editable self) {
		if (this.win.srv == null) return; // the entry fires while the window is built
		if (this.win.opts.server) {
			if (this.win.suppress_search) return;
			this.win.srv.update();
			this.win.srv.cursor_first(); // like fzf's `change:first'
			return;
		}
		// a highlight may sit on something no longer shown (with --multi
		// the marks survive further searching, so they are left alone)
		if (!this.win.opts.multi) this.win.srv.clear_cursor();
		this.win.srv.update();
	}

	internal void on_search_focus_in() {
		if (this.win.opts.server) return;
		if (!this.win.opts.multi) this.win.srv.clear_cursor();
	}

	// the entry's text field is a child widget: that is what has the focus
	internal bool entry_has_focus() {
		if (this.win.search_entry == null) return false;
		var f = this.win.get_focus();
		return f != null && (f == this.win.search_entry || f.is_ancestor(this.win.search_entry));
	}

	// the keyboard goes to the search box when it is shown, else to the window
	internal void focus_content() {
		if (this.win.search_entry != null && (this.win.abar == null || this.win.abar.search_shown())) {
			this.win.search_entry.grab_focus();
			this.win.search_entry.set_position(-1);
		} else if (this.win.search_entry == null) {
			this.win.srv.box().grab_focus();
		} else {
			this.win.set_focus(null);
		}
	}

	// the search box replaces the path bar while it has text (or was asked for)
	internal void on_search_visibility() {
		if (this.win.abar == null) return;
		this.win.abar.set_search_on(this.win.search_entry.text.length > 0);
	}

	internal void on_search_leave() {
		if (this.win.abar == null || this.win.search_entry.text.length > 0) return;
		this.win.abar.set_search_on(false);
	}

	// the search button, ctrl-f: show the box and type, or hide it and go back
	internal void show_search(bool on) {
		if (this.win.abar == null || this.win.search_entry == null) return;
		if (on) {
			this.win.abar.set_search_on(true);
			this.win.search_entry.grab_focus();
			this.win.search_entry.set_position(-1);
		} else {
			this.win.search_entry.text = "";
			this.win.abar.set_search_on(false);
			this.focus_content();
		}
	}

	// ctrl-l, a click on the path bar: the client's goto card, else an inline edit
	internal void edit_path() {
		if (!this.win.abar.path.visible) return;
		if (this.win.vs.path_card) {
			this.win.events.emit("key", event_arg("path-card:", this.win.vs.path));
		} else {
			this.win.abar.path.begin_edit();
		}
	}

	internal void focus_search() {
		if (this.win.popups.dialog != null && this.win.popups.dialog.active) return;
		if (this.win.popups.choice != null && this.win.popups.choice.active) return;
		if (this.win.search_entry == null) return;
		if (this.win.abar != null && !this.win.abar.search_shown()) {
			this.show_search(true);
			return;
		}
		int pos = this.win.search_entry.cursor_position;
		this.win.search_entry.grab_focus();
		this.win.search_entry.select_region(pos, pos);
	}

	// after a click in the list: the keyboard stays with the search box if it is shown
	internal void keep_focus() {
		if (this.win.popups.dialog != null && this.win.popups.dialog.active) return;
		if (this.win.popups.choice != null && this.win.popups.choice.active) return;
		if (this.win.search_entry == null) return;
		if (this.win.abar != null && !this.win.abar.search_shown()) {
			this.win.set_focus(null);
			return;
		}
		int pos = this.win.search_entry.cursor_position;
		this.win.search_entry.grab_focus();
		this.win.search_entry.select_region(pos, pos);
	}
}
