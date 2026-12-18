// Grid, list and details layouts, and zooming the icons.
class Layout {
	private GMenuWin win;

	// icon sizes the zoom steps through, for the grid and for the list
	private const int[] ZOOM_GRID = { 32, 48, 64, 96, 128, 192, 256 };
	private const int[] ZOOM_LIST = { 16, 24, 32, 48, 64 };

	public Layout(GMenuWin win) {
		this.win = win;
	}

	internal int          zoom_grid     = 0;   // icon size the user zoomed to, 0: the default

	internal int  zoom_list  = 0;
	internal bool grid_horiz = false;

	internal int grid_isize   = 64;
	internal int grid_maxcols = 7;

	internal int         grid_maxlbl = 15;
	internal Gtk.Button? layout_btn  = null;

	internal  string       current_layout = "";

	internal string effective_layout() {
		string l = this.win.vs.layout != "" ? this.win.vs.layout : this.win.opts.layout;
		if (l == "detail" && this.win.vs.columns != "") return "detail";
		return l == "list" ? "list" : "grid";
	}

	// Applies the effective layout (a view may force one, else the
	// user's own choice): a list is the horizontal, one-column,
	// small-icon form of the same items.
	internal void apply_layout() {
		string want = this.effective_layout();
		if (want == this.current_layout) return;
		this.current_layout = want;

		this.win.srv.set_mode(want);
		if (want == "list" || want == "detail") {
			this.win.opts.horiz   = true;
			this.win.opts.maxcols = 1;
			this.win.opts.maxlbl  = 1000;
			this.win.opts.isize   = this.grid_isize > 0
				? (this.zoom_list > 0 ? this.zoom_list : int.min(this.grid_isize, 24)) : 0;
		} else {
			this.win.opts.horiz   = this.grid_horiz;
			this.win.opts.maxcols = this.grid_maxcols;
			this.win.opts.maxlbl  = this.grid_maxlbl;
			this.win.opts.isize   = this.zoom_grid > 0 && this.grid_isize > 0 ? this.zoom_grid : this.grid_isize;
		}
		this.win.srv.rows.relayout_factory();
		if (this.layout_btn != null) {
			// shows what a click switches to
			this.layout_btn.set_label(this.next_layout() == "list" ? "List" : (this.next_layout() == "detail" ? "Details" : "Grid"));
		}
	}

	// grid, then list, then (when the view has columns) details
	internal string next_layout() {
		switch (this.current_layout) {
		case "grid": return "list";
		case "list": return this.win.vs.columns != "" ? "detail" : "grid";
		default:     return "grid";
		}
	}

	internal void toggle_layout() {
		if (this.win.vs.layout != "") return; // this.win view insists on one
		this.set_layout(this.next_layout());
	}

	internal void set_layout(string l) {
		if (this.win.vs.layout != "") return;
		if (l == "detail" && this.win.vs.columns == "") return;
		this.win.opts.layout = l;
		this.apply_layout();
		if (this.win.state != null) {
			this.win.state.set_int("layout", l == "grid" ? 1 : l == "list" ? 2 : 3);
		}
	}

	// dir: 1 bigger, -1 smaller, 0 back to the default
	internal void zoom(int dir) {
		bool list = this.current_layout != "grid";
		if (this.win.opts.isize <= 0) return;
		unowned int[] steps = list ? ZOOM_LIST : ZOOM_GRID;
		int now = this.win.opts.isize;
		int nz = 0;
		if (dir > 0) {
			foreach (int s in steps) if (s > now) { nz = s; break; }
			if (nz == 0) return;
		} else if (dir < 0) {
			for (int i = steps.length - 1; i >= 0; i--) if (steps[i] < now) { nz = steps[i]; break; }
			if (nz == 0) return;
		}
		if (list) this.zoom_list = nz; else this.zoom_grid = nz;
		if (this.win.state != null) this.win.state.set_int(list ? "zoom-list" : "zoom-grid", nz);
		this.current_layout = ""; // so that apply_layout() works through the sizes again
		this.apply_layout();
		this.win.srv.refresh_rows();
	}
}
