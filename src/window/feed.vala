// Adding, replacing and deleting items.
class Feed {
	private GMenuWin win;

	public Feed(GMenuWin win) {
		this.win = win;
	}

	internal void push_real(Item item) {
		if (item.where == "toolbar") {
			this.win.toolbar.push_toolbar_item(item);
			return;
		}

		if (item.id != "" && this.id_index.has_key(item.id)) {
			int idx = this.id_index[item.id];
			item.i = idx;
			this.win.items[idx] = item;
			this.win.srv.replace_at(idx, item);
		} else {
			item.i = this.win.items.length;
			this.win.items += item;
			this.win.srv.push(item);
			if (item.id != "") {
				this.id_index[item.id] = item.i;
			}

			// set initial index (an append only; a replacement doesn't
			// change how many items there are, so this.win wouldn't apply)
			if (this.win.opts.index >= 0 &&
				this.win.items.length - 1 == this.win.opts.index && !this.win.opts.server) {
				this.win.srv.cursor_to_index(this.win.opts.index);
			}
		}
	}

	internal void delete_by_id_real(string id) {
		if (id == "") return;

		for (int i = 0; i < this.win.toolbar.toolbar_items.size; i++) {
			if (this.win.toolbar.toolbar_items[i].id == id) {
				this.win.toolbar.toolbar_items.remove_at(i);
				this.win.toolbar.rebuild_toolbar();
				return;
			}
		}

		if (!this.id_index.has_key(id)) return;
		int idx = this.id_index[id];
		this.win.srv.remove_at(idx);
		this.id_index.unset(id);

		// every item after `idx' shifts down by one, in both the array
		// and its own `.i', to match GTK's own reindexing of the
		// flowbox once the widget at `idx' is gone
		var new_items = new Item[this.win.items.length - 1];
		for (int i = 0; i < this.win.items.length; i++) {
			if (i == idx) continue;
			int new_i = i < idx ? i : i - 1;
			this.win.items[i].i = new_i;
			new_items[new_i] = this.win.items[i];
		}
		this.win.items = new_items;

		// ...and so does id_index's own record of anything past `idx'
		var to_shift = new Gee.ArrayList<string>();
		foreach (var k in this.id_index.keys) {
			if (this.id_index[k] > idx) to_shift.add(k);
		}
		foreach (var k in to_shift) {
			this.id_index[k] = this.id_index[k] - 1;
		}

		this.win.srv.update();
	}

	// cmd=delete id=... (commands.vala's frag_dispatch_cmd()). A non-matching
	// id is a silent no-op, the same leniency push_real()'s id-based
	// replace already has -- e.g. a script re-sending `cmd=delete
	// id=battery' after that item is already gone shouldn't be an error.
	internal void delete_by_id(string id) {
		this.win.queue.run_ui(() => {
			this.delete_by_id_real(id);
			return false;
		});
	}

	internal void delete_all_real() {
		this.win.srv.remove_all();
		if (!this.win.opts.server) this.win.srv.start_classic();
		this.win.items = {};
		this.id_index.clear();

		this.win.toolbar.toolbar_items.clear();
		this.win.toolbar.rebuild_toolbar();

	}

	// cmd=delete-all (commands.vala's frag_dispatch_cmd()).
	internal void delete_all() {
		this.win.queue.run_ui(() => {
			this.delete_all_real();
			return false;
		});
	}

	internal void push(Item item, bool loading=false) {
		this.win.queue.run_ui(() => {
			this.push_real(item);
			if (loading) {
				this.win.queue.loading_dirty = true;
			}
			return false;
		});
	}

	// --server's items-begin: a raw line is the item, nothing parsed
	internal void push_raw(string line) {
		this.win.queue.run_ui(() => {
			var it = new Item.raw(line);
			if (this.win.vs.delim != "") it.apply_fields(this.win.vs.delim, this.win.vs.display_field, this.win.vs.value_field);
			this.push_real(it);
			return false;
		});
	}

	internal void loading_update() {
		if (this.win.search_entry == null) {
			return;
		}
		string txt;
		if (this.win.items.length == 0) {
			txt = "Loading...";
		} else {
			txt = "Loading " +
				this.win.items.length.to_string() +
				" items...";
		}
		this.win.search_entry.set_placeholder_text(txt);
	}

	internal void loading_end() {
		// queued behind every push, so it always lands after the last one
		this.win.queue.run_ui(() => {
			this.win.queue.loading_dirty = false;
			if (this.win.search_entry != null) {
				this.win.search_entry.set_placeholder_text(null);
			}
			return false;
		});
	}

	// Maps a non-empty Item.id to its position in `items', so push_real()
	// can tell a later item with the same id apart from a genuinely new
	// one and replace in place instead of appending.
	internal Gee.HashMap<string, int> id_index = new Gee.HashMap<string, int>();
}
