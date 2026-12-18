// The item list of --server mode: a Gio.ListStore of Items behind a filter
// and a selection model, shown by a Gtk.GridView. Only the rows in view
// have widgets (they are recycled while scrolling), so a big directory
// costs a model, not a widget per item.
//
// Vocabulary: the "cursor" is the item keyboard navigation and the
// preview follow; the "marks" are the selection (ctrl-click, rubber band,
// space). In a view that is not multi, there are no marks.

class RowWidget : Gtk.Box {
	public Gtk.Image?      img       = null;
	public Gtk.Label       lbl;
	public Gtk.ListItem    li;
	public Item?           item      = null;
	public ulong           notify_id = 0;
	public Gtk.DragSource? ds        = null;

	public RowWidget(Gtk.ListItem li, bool horiz) {
		Object(orientation: horiz ? Gtk.Orientation.HORIZONTAL : Gtk.Orientation.VERTICAL,
			   spacing: 0);
		this.li = li;
		this.add_css_class("itemrow");
		this.hexpand = true;
		this.vexpand = true;
		this.lbl = new Gtk.Label("");
		this.lbl.set_ellipsize(Pango.EllipsizeMode.END);
	}
}

class ModelList : Object {
	internal Details details;
	internal RowFactory rows;
	public signal void cursor_changed();
	public signal void stats_changed(); // counts shown/total/marked may have changed

	internal GMenuWin            win;
	private  GLib.ListStore      store;
	private  Gtk.CustomFilter    filter;
	private  Gtk.FilterListModel fmodel;
	private  Gtk.SortListModel   sortm;
	private  GLib.ListModel      lm;    // what is shown: filtered, then sorted
	internal Gtk.ColumnView      colview;
	private  string              mode = "grid";
	internal Gtk.SelectionModel? sel  = null;
	internal Gtk.GridView        view;
	internal Gtk.ListView        lview; // the list layout: one row each, no cell around it
	private  Gtk.ScrolledWindow  scroll;

	internal int64                   ctx_hit    = 0; // when a row took the right click
	internal Item?                   cursor     = null;
	private  int                     cursor_pos = -1;
	private  string[]                tokens     = {};
	private  bool                    filling    = true;
	private  bool                    in_sync    = false;
	private  GLib.GenericArray<Item> pending    = new GLib.GenericArray<Item>();

	public ModelList(GMenuWin win) {
		this.win     = win;
		this.details = new Details(this);
		this.rows    = new RowFactory(this);

		this.store  = new GLib.ListStore(typeof(Item));
		this.filter = new Gtk.CustomFilter((o) => this.shown((Item) o));
		this.fmodel = new Gtk.FilterListModel(this.store, this.filter);
		this.fmodel.incremental = false;

		this.colview = new Gtk.ColumnView(null);
		this.colview.add_css_class("itemview");
		this.colview.hexpand = true;
		this.colview.vexpand = true;
		this.colview.show_column_separators = false;
		this.colview.show_row_separators = false;
		this.colview.single_click_activate = false;
		this.colview.activate.connect((pos) => this.win.activate_cursor());
		this.details.msorter = new Gtk.MultiSorter();
		this.details.msorter.append(new Gtk.CustomSorter((a, b) => this.details.cmp_group((Item) a, (Item) b)));
		this.details.msorter.append(this.colview.sorter);
		this.sortm = new Gtk.SortListModel(this.fmodel, this.details.msorter);
		this.lm = this.sortm;
		this.colview.sorter.changed.connect(() => {
			trace("sort changed");
			if (this.win.state != null && this.details.sort_restored) {
				string sp = this.details.sort_spec();
				var p = sp.split(":");
				this.win.state.set_int("sort-col", sp == "" ? 0 : int.parse(p[0]));
				this.win.state.set_int("sort-desc", p.length > 1 ? 1 : 0);
			}
			GLib.Idle.add(() => { this.scroll_to_cursor(); trace("sort idle"); return false; }, GLib.Priority.LOW);
		});

		this.view = new Gtk.GridView(null, null);
		this.view.single_click_activate = false;
		this.view.add_css_class("itemview");
		this.view.hexpand = true;
		this.view.vexpand = true;
		this.view.activate.connect((pos) => this.win.activate_cursor());

		this.scroll = new Gtk.ScrolledWindow();
		this.lview = new Gtk.ListView(null, null);
		this.lview.single_click_activate = false;
		this.lview.add_css_class("itemview");
		this.lview.add_css_class("listrows");
		this.lview.hexpand = true;
		this.lview.vexpand = true;
		this.lview.activate.connect((pos) => this.win.activate_cursor());
		this.scroll.child = this.view;

		this.win.icons.vadj    = this.scroll.get_vadjustment();
		this.win.icons.content = this.view;
		Dnd.attach(this.scroll, () => this.win.vs.dnd, (m, p) => this.win.events.dnd_drop("", m, p));
		this.scroll.hexpand = true;
		this.scroll.vexpand = true;
		this.scroll.hscrollbar_policy = Gtk.PolicyType.NEVER;
		// right click between the items
		var bg = new Gtk.GestureClick();
		bg.button = 3;
		bg.pressed.connect((n, x, y) => {
			if (GLib.get_monotonic_time() - this.ctx_hit < 300000) return;
			if (this.win.events.is_awaiting()) return;
			this.clear_marks();
			this.win.popups.show_context(true, this.scroll, x, y);
		});
		this.scroll.add_controller(bg);
		// a click on the empty space clears the selection
		var empty = new Gtk.GestureClick();
		empty.button = 1;
		empty.propagation_phase = Gtk.PropagationPhase.CAPTURE;
		empty.pressed.connect((n, x, y) => {
			if (this.win.events.is_awaiting()) return;
			var st = empty.get_current_event_state();
			if ((st & (Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.SHIFT_MASK)) != 0) return;
			var w = this.scroll.pick(x, y, Gtk.PickFlags.DEFAULT);
			for (var c = w; c != null && c != this.scroll; c = c.get_parent()) {
				if (c is RowWidget) return;
				string css = c.get_css_name();
				if (css == "scrollbar" || css == "header" || css == "button") return;
			}
			this.clear_marks();
		});
		this.scroll.add_controller(empty);
		this.rows.relayout_factory();
	}

	public Gtk.ScrolledWindow box() {
		return this.scroll;
	}

	// ---- content -------------------------------------------------------

	private bool shown(Item it) {
		if (this.tokens.length == 0) return true;
		return it.matches_all(this.tokens);
	}

	// view-begin: nothing is shown or filtered until the view is committed
	public void begin_fill() {
		this.filling = true;
		this.view.model = null; this.lview.model = null;
		this.colview.model = null;
		this.sel = null;
	}

	// view-commit: the whole batch goes into the model in one step
	public void end_fill() {
		if (this.pending.length > 0) {
			var arr = new Object[this.pending.length];
			for (int i = 0; i < arr.length; i++) arr[i] = this.pending[i];
			this.store.splice(this.store.get_n_items(), 0, arr);
			this.pending.remove_range(0, this.pending.length);
		}
		this.filling = false;
		this.compute_tokens();
		this.filter.changed(Gtk.FilterChange.DIFFERENT);
		if (this.win.vs.multi) {
			var ms = new Gtk.MultiSelection(this.lm);
			ms.selection_changed.connect(this.on_sel_changed);
			this.sel = ms;
		} else {
			this.sel = new Gtk.NoSelection(this.lm);
		}
		this.view.enable_rubberband = this.win.vs.multi;
		this.lview.enable_rubberband = this.win.vs.multi;
		this.colview.enable_rubberband = this.win.vs.multi;
		this.view.model = this.sel;
		this.lview.model = this.sel;
		this.colview.model = this.sel;
		this.apply_marks();
		this.rows.relayout_factory();
		this.stats_changed();
	}

	public void push(Item item) {
		item.win = this.win;
		if (this.filling) {
			this.pending.add(item);
		} else {
			this.store.append(item);
		}
	}

	public void replace_at(int idx, Item item) {
		item.win = this.win;
		if (this.filling) {
			this.pending[idx] = item;
			return;
		}
		var old = (Item) this.store.get_item(idx);
		item.marked = old.marked;
		bool was_cursor = old == this.cursor;
		this.store.splice(idx, 1, new Object[] { item });
		if (was_cursor) {
			this.cursor = item;
			item.is_cursor = true;
		}
		this.apply_marks();
		this.stats_changed();
	}

	public void remove_at(int idx) {
		if (this.filling) {
			this.pending.remove_index(idx);
			return;
		}
		var old = (Item) this.store.get_item(idx);
		if (old == this.cursor) {
			this.cursor = null;
			this.cursor_pos = -1;
		}
		this.store.remove(idx);
		this.stats_changed();
	}

	public void remove_all() {
		this.pending.remove_range(0, this.pending.length);
		this.cursor     = null;
		this.cursor_pos = -1;
		if (!this.filling) { this.view.model = null; this.lview.model = null; this.colview.model = null; }
		this.store.remove_all();
		this.sel = null;
		this.filling = true;
	}

	// ---- filter --------------------------------------------------------

	private void compute_tokens() {
		string q = this.win.search_entry != null
			? this.win.search_entry.text.down() : "";
		this.tokens = {};
		foreach (var t in q.split(" ")) {
			if (t != "") this.tokens += t;
		}
	}

	// the query changed
	public void update() {
		if (this.filling) return;
		trace("filter start");
		this.compute_tokens();
		this.filter.changed(Gtk.FilterChange.DIFFERENT);
		this.apply_marks();
		trace("filter done, %d shown".printf(this.count_shown()));
		if (this.cursor != null && this.pos_of(this.cursor) < 0) {
			this.set_cursor(null, false);
		}
		this.win.icons.reprioritize();
		this.stats_changed();
	}

	// ---- cursor ---------------------------------------------------------

	internal int pos_of(Item it) {
		if (this.cursor_pos >= 0 && this.cursor_pos < (int) this.lm.get_n_items() &&
			this.lm.get_item(this.cursor_pos) == it) {
			return this.cursor_pos;
		}
		uint n = this.lm.get_n_items();
		for (uint i = 0; i < n; i++) {
			if (this.lm.get_item(i) == it) return (int) i;
		}
		return -1;
	}

	public int count_shown() {
		return (int) this.lm.get_n_items();
	}

	public bool is_filling() {
		return this.filling;
	}

	public int count_total() {
		return (int) this.store.get_n_items() + (int) this.pending.length;
	}

	public int count_marked() {
		int n = 0;
		uint c = this.lm.get_n_items();
		for (uint i = 0; i < c; i++) if (((Item) this.lm.get_item(i)).marked) n++;
		return n;
	}

	// what a command applies to: the marked items, else the one under the cursor
	public Gee.ArrayList<Item> target_items() {
		var res = new Gee.ArrayList<Item>();
		uint n = this.lm.get_n_items();
		for (uint i = 0; i < n; i++) {
			var it = (Item) this.lm.get_item(i);
			if (it.marked) res.add(it);
		}
		if (res.size == 0 && this.cursor != null) res.add(this.cursor);
		return res;
	}

	// ---- classic modes (apps, dmenu, --multi) ----

	// an empty model at once: the items are appended as they arrive
	public void start_classic() {
		this.filling = true;
		this.end_fill();
	}

	public void clear_cursor() {
		this.set_cursor(null, false);
	}

	public Item? shown_at(int pos) {
		if (pos < 0 || pos >= (int) this.lm.get_n_items()) return null;
		return (Item) this.lm.get_item(pos);
	}

	public Item? first_shown() {
		return this.shown_at(0);
	}

	public Item? last_shown() {
		return this.shown_at((int) this.lm.get_n_items() - 1);
	}

	// all shown items marked, or, if they all are, none
	public void toggle_mark_all() {
		uint n = this.lm.get_n_items();
		bool all = n > 0;
		for (uint i = 0; i < n && all; i++) if (!((Item) this.lm.get_item(i)).marked) all = false;
		if (all) {
			var ms = this.sel as Gtk.MultiSelection;
			if (ms != null) ms.unselect_all();
		} else {
			this.mark_all_shown();
		}
	}

	// Up/Down/Left/Right as the classic modes have them: no cursor yet
	// goes to an end, and the ends wrap around
	public void classic_move(bool back, bool rows) {
		var cur = this.cursor;
		if (cur == null || this.pos_of(cur) < 0) {
			if (back) this.cursor_last(); else this.cursor_first();
			return;
		}
		if (back && cur == this.first_shown()) { this.cursor_last(); return; }
		if (!back && cur == this.last_shown()) { this.cursor_first(); return; }
		if (rows) this.cursor_rows(!back); else this.cursor_step(back ? -1 : 1);
	}

	public void cursor_to_item(Item it) {
		this.set_cursor(it, false);
	}

	// rows that are shown get their widgets again (an icon size changed)
	public void refresh_rows() {
		if (this.sel == null) return;
		this.colview.model = null;
		this.colview.model = this.sel;
		this.rows.cell_w = 0;
		this.rows.cell_h = 0;
	}

	public Item? cursor_item() {
		return this.cursor;
	}

	// the index among all items (what events report), -1 for none
	public int cursor_index() {
		return this.cursor != null ? this.cursor.i : -1;
	}

	internal void set_cursor(Item? it, bool scroll) {
		if (this.cursor != null) this.cursor.is_cursor = false;
		this.cursor = it;
		this.cursor_pos = -1;
		if (it != null) {
			it.is_cursor = true;
			this.cursor_pos = this.pos_of(it);
			if (scroll && this.cursor_pos >= 0) this.scroll_to_pos(this.cursor_pos);
		}
		this.cursor_changed();
	}

	public void cursor_to_pos(int pos, bool scroll = true) {
		int n = this.count_shown();
		if (n == 0) { this.set_cursor(null, false); return; }
		pos = int.max(0, int.min(n - 1, pos));
		this.set_cursor((Item) this.lm.get_item(pos), scroll);
	}

	// by index among all items; false if there is no such shown item
	public bool cursor_to_index(int idx, bool scroll = true) {
		if (idx < 0 || idx >= (int) this.store.get_n_items()) return false;
		var it = (Item) this.store.get_item(idx);
		if (this.pos_of(it) < 0) return false;
		this.set_cursor(it, scroll);
		return true;
	}

	public void cursor_first() {
		this.cursor_to_pos(0);
	}

	public void cursor_last() {
		this.cursor_to_pos(this.count_shown() - 1);
	}

	private int cur_pos() {
		return this.cursor != null ? this.pos_of(this.cursor) : -1;
	}

	public void cursor_step(int delta) {
		int p = this.cur_pos();
		if (p < 0) { this.cursor_first(); return; }
		this.cursor_to_pos(p + delta);
	}

	// the number of columns the grid currently has
	private int columns() {
		if (this.win.layout.current_layout == "list" || this.win.layout.current_layout == "detail") return 1;

		// count the cells that share the top row: right after a resize
		// the measured cell width is stale, the real layout is not
		double top = double.MAX;
		for (var c = this.view.get_first_child(); c != null; c = c.get_next_sibling()) {
			if (!c.get_visible() || !c.get_mapped()) continue;
			Graphene.Rect r;
			if (!c.compute_bounds(this.view, out r)) continue;
			if (r.origin.y < top) top = r.origin.y;
		}
		if (top != double.MAX) {
			int cnt = 0;
			for (var c = this.view.get_first_child(); c != null; c = c.get_next_sibling()) {
				if (!c.get_visible() || !c.get_mapped()) continue;
				Graphene.Rect r;
				if (!c.compute_bounds(this.view, out r)) continue;
				if ((r.origin.y - top).abs() < 2) cnt++;
			}
			if (cnt > 0) return cnt;
		}

		int w = this.scroll.get_width();
		if (this.rows.cell_w <= 0 || w <= 0) return int.max(1, this.win.opts.maxcols);
		int c = w / this.rows.cell_w;
		return int.max(1, int.min(c, this.win.opts.maxcols));
	}

	public void cursor_rows(bool down, int times = 1) {
		int p = this.cur_pos();
		if (p < 0) { this.cursor_first(); return; }
		int cols = this.columns();
		int n = this.count_shown();
		int np = p + (down ? 1 : -1) * cols * times;
		if (np >= n) {
			// the last row may be short: go to the last item, but not
			// past it, and only if that is a different row
			if (p / cols == (n - 1) / cols) return;
			np = n - 1;
		}
		if (np < 0) {
			if (p < cols) return;
			np = 0;
		}
		this.cursor_to_pos(np);
	}

	public int rows_per_page() {
		int h = this.scroll.get_height();
		if (this.rows.cell_h <= 0 || h <= 0) return 8;
		return int.max(1, h / this.rows.cell_h - 1);
	}

	public void scroll_to_pos(int pos) {
		if (pos < 0) return;
		if (this.mode == "detail") {
			this.colview.scroll_to((uint) pos, null, Gtk.ListScrollFlags.NONE, null);
		} else {
			if (this.mode == "list") this.lview.scroll_to((uint) pos, Gtk.ListScrollFlags.NONE, null);
			else this.view.scroll_to((uint) pos, Gtk.ListScrollFlags.NONE, null);
		}
	}

	public void scroll_to_cursor() {
		int p = this.cur_pos();
		if (p >= 0) this.scroll_to_pos(p);
	}

	// ---- marks ----------------------------------------------------------

	private void on_sel_changed(uint position, uint n_items) {
		if (this.in_sync) return;
		this.stats_changed();
		for (uint i = position; i < position + n_items; i++) {
			var it = (Item) this.lm.get_item(i);
			it.marked = this.sel.is_selected(i);
		}
	}

	// the selection model forgets what is filtered out; the items do not
	private void apply_marks() {
		var ms = this.sel as Gtk.MultiSelection;
		if (ms == null) return;
		this.in_sync = true;
		var bs = new Gtk.Bitset.empty();
		uint n = this.lm.get_n_items();
		for (uint i = 0; i < n; i++) {
			if (((Item) this.lm.get_item(i)).marked) bs.add(i);
		}
		ms.set_selection(bs, new Gtk.Bitset.range(0, n));
		this.in_sync = false;
	}

	public void toggle_cursor_mark() {
		var ms = this.sel as Gtk.MultiSelection;
		int p = this.cur_pos();
		if (ms == null || p < 0) return;
		if (ms.is_selected(p)) ms.unselect_item(p); else ms.select_item(p, false);
	}

	public void mark_all_shown() {
		var ms = this.sel as Gtk.MultiSelection;
		if (ms != null) ms.select_all();
	}

	public void clear_marks() {
		var ms = this.sel as Gtk.MultiSelection;
		if (ms != null) ms.unselect_all();
		// items that are filtered out are not in the model
		for (uint i = 0; i < this.store.get_n_items(); i++) {
			((Item) this.store.get_item(i)).marked = false;
		}
	}

	// the marked items only (no fallback to the cursor); how many
	public uint marked_values_into(Gee.ArrayList<string> res) {
		uint c = 0;
		uint n = this.lm.get_n_items();
		for (uint i = 0; i < n; i++) {
			var it = (Item) this.lm.get_item(i);
			if (it.marked) { res.add(it.get_value()); c++; }
		}
		return c;
	}

	// mark these items (by value) again after a view was rebuilt
	public void mark_values(Gee.ArrayList<string> values) {
		var ms = this.sel as Gtk.MultiSelection;
		if (ms == null) return;
		var want = new Gee.HashSet<string>();
		foreach (var v in values) want.add(v);
		uint n = this.lm.get_n_items();
		for (uint i = 0; i < n; i++) {
			var it = (Item) this.lm.get_item(i);
			if (want.contains(it.get_value())) ms.select_item(i, false);
		}
	}

	// What an event reports: the marked items, in order, or, if nothing
	// is marked, the one under the cursor
	public Gee.ArrayList<string> collect_values() {
		var res = new Gee.ArrayList<string>();
		uint n = this.lm.get_n_items();
		for (uint i = 0; i < n; i++) {
			var it = (Item) this.lm.get_item(i);
			if (it.marked) res.add(it.get_value());
		}
		if (res.size == 0 && this.cursor != null) res.add(this.cursor.get_value());
		return res;
	}

	// ---- modes -----------------------------------------------------------

	// "grid", "list" or "detail": what the rows look like
	public void set_mode(string m) {
		if (m == this.mode) return;
		this.mode = m;
		this.win.icons.content = m == "detail" ? (Gtk.Widget) this.colview : (m == "list" ? (Gtk.Widget) this.lview : (Gtk.Widget) this.view);
		this.scroll.child = m == "detail" ? (Gtk.Widget) this.colview :
			m == "list" ? (Gtk.Widget) this.lview : (Gtk.Widget) this.view;
		GLib.Idle.add(() => { this.scroll_to_cursor(); return false; });
	}

}
