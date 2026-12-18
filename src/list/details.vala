// Details columns, grouping and sorting.
class Details {
	private ModelList list;

	public Details(ModelList list) {
		this.list = list;
	}

	internal string             cols_spec = "";

	internal Gee.ArrayList<ColSpec> cols = new Gee.ArrayList<ColSpec>();
	internal Gtk.MultiSorter        msorter;

	internal string group_field   = "";
	internal bool   sort_restored = false;

	internal int cmp_group(Item a, Item b) {
		if (this.group_field == "") return 0;
		if (this.group_field == "@dir") {
			// folders before files
			int da = FileAttr.is_dir(a, this.list.win.vs.base_dir) ? 0 : 1;
			int db = FileAttr.is_dir(b, this.list.win.vs.base_dir) ? 0 : 1;
			return da - db;
		}
		int k = int.parse(this.group_field);
		string x = a.fields != null && k >= 1 && k <= a.fields.length ? a.fields[k - 1] : "";
		string y = b.fields != null && k >= 1 && k <= b.fields.length ? b.fields[k - 1] : "";
		return GLib.strcmp(x, y);
	}

	// the settings a view carries: columns, grouping, initial sort
	internal void set_view_options(ViewState vs) {
		this.group_field = vs.group_field;
		this.group_changed();
		if (vs.columns != this.cols_spec) {
			this.cols_spec = vs.columns;
			this.build_columns(vs);
		}
		if (vs.sort == "" && this.cols.size > 0 && !this.sort_restored) {
			// the sort the user last chose (--state-key)
			this.sort_restored = true;
			if (this.list.win.state != null && this.list.win.state.get_int("sort-col", 0) > 0) {
				this.sort_by("%d%s".printf(this.list.win.state.get_int("sort-col", 0),
					this.list.win.state.get_int("sort-desc", 0) == 1 ? ":desc" : ""));
			} else if (vs.sort_default != "") {
				this.sort_by(vs.sort_default); // until the user picks one
			}
		}
		if (vs.sort != "" && this.cols.size > 0) {
			var p = vs.sort.split(":");
			int k = int.parse(p[0]) - 1;
			var list = this.list.colview.columns;
			if (k >= 0 && k < (int) list.get_n_items()) {
				this.list.colview.sort_by_column((Gtk.ColumnViewColumn) list.get_item(k),
					p.length > 1 && p[1] == "desc" ? Gtk.SortType.DESCENDING : Gtk.SortType.ASCENDING);
			}
		}
	}

	internal void group_changed() {
		this.msorter.changed(Gtk.SorterChange.DIFFERENT);
	}

	internal void build_columns(ViewState vs) {
		var list = this.list.colview.columns;
		// the sort goes to the same column of the new set
		string keep = this.sort_spec();
		bool was = this.sort_restored;
		this.sort_restored = false;
		this.list.colview.sort_by_column(null, Gtk.SortType.ASCENDING);
		while (list.get_n_items() > 0) {
			this.list.colview.remove_column((Gtk.ColumnViewColumn) list.get_item(0));
		}
		this.cols = ColSpec.parse(vs.columns);
		bool first = true;
		foreach (var spec in this.cols) {
			var sp = spec;
			var f = new Gtk.SignalListItemFactory();
			bool with_icon = first && this.list.win.opts.isize > 0;
			f.setup.connect((o) => {
				var li = (Gtk.ListItem) o;
				var cell = new RowWidget(li, true);
				cell.add_css_class("cell");
				if (with_icon) {
					cell.img = new Gtk.Image();
					box_pack(cell, cell.img);
				}
				cell.lbl.set_halign(Gtk.Align.START);
				cell.lbl.set_max_width_chars(200);
				box_pack(cell, cell.lbl, true, with_icon ? 8 : 0);
				this.list.rows.attach_click(cell);
				li.child = cell;
				li.focusable = false;
			});
			f.bind.connect((o) => {
				var li = (Gtk.ListItem) o;
				var cell = (RowWidget) li.child;
				var it = (Item) li.item;
				cell.item = it;
				this.list.rows.live_rows.add(cell);
				string raw = sp.raw(it, this.list.win.vs.base_dir);
				if (it.fields == null && sp.field == "1" && it.markup != null) {
					cell.lbl.set_markup(it.markup);
				} else if (raw.index_of_char(0x1b) >= 0) {
					cell.lbl.set_markup(ansi_to_pango(raw));
				} else {
					cell.lbl.set_text(raw);
				}
				this.list.rows.paint_cursor(cell, it);
				cell.notify_id = it.notify["is-cursor"].connect(() => this.list.rows.paint_cursor(cell, it));
				if (cell.img != null) {
					int z = int.max(16, this.list.win.opts.isize);
					cell.img.set_size_request(z, z);
					this.list.rows.request_icon(cell, it, z);
				}
			});
			f.unbind.connect((o) => this.list.rows.unbind_row((Gtk.ListItem) o));
			var col = new Gtk.ColumnViewColumn(sp.title, f);
			col.resizable = true;
			if (sp.width > 0) col.fixed_width = sp.width; else if (first) col.expand = true;
			col.sorter = new Gtk.CustomSorter((a, b) => sp.compare((Item) a, (Item) b, this.list.win.vs.base_dir));
			this.list.colview.append_column(col);
			first = false;
		}
		if (keep != "" && this.cols.size > 0) this.sort_by(keep);
		this.sort_restored = was;
	}

	// "COLUMN" or "COLUMN:desc" (1-based) of the column the list is sorted by, "" for none
	internal string sort_spec() {
		var s = this.list.colview.sorter as Gtk.ColumnViewSorter;
		if (s == null) return "";
		var col = s.get_primary_sort_column();
		if (col == null) return "";
		uint n = this.list.colview.columns.get_n_items();
		for (uint i = 0; i < n; i++) {
			if (this.list.colview.columns.get_item(i) == col) {
				return "%u%s".printf(i + 1, s.get_primary_sort_order() == Gtk.SortType.DESCENDING ? ":desc" : "");
			}
		}
		return "";
	}

	internal void sort_by(string spec) {
		var p = spec.split(":");
		int k = int.parse(p[0]) - 1;
		uint n = this.list.colview.columns.get_n_items();
		if (k < 0 || k >= (int) n) return;
		this.list.colview.sort_by_column((Gtk.ColumnViewColumn) this.list.colview.columns.get_item(k),
			p.length > 1 && p[1] == "desc" ? Gtk.SortType.DESCENDING : Gtk.SortType.ASCENDING);
	}

	internal void sort_reverse() {
		string cur = this.sort_spec();
		if (cur == "") cur = "1";
		var p = cur.split(":");
		this.sort_by(p[0] + (p.length > 1 ? "" : ":desc"));
	}
}
