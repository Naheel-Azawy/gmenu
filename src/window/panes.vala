// Which panes (sidebar, preview) show and how wide, following the window width unless the user chose.
class Panes {
	private GMenuWin win;

	public Panes(GMenuWin win) {
		this.win = win;
	}

	// the panes follow the width of the window
	internal const int SIDE_MIN_W = 760;  // narrower: the sidebar goes over the list
	internal const int PV_MIN_W   = 1000; // narrower: the preview hides itself
	internal const int NARROW_W   = 560;  // narrower: buttons marked narrow=hide go too
	internal const int EDGE_GAP   = 12;   // the list's margin on a side with no pane

	// what the user chose: 0 follows the width, 1 shown, -1 hidden
	internal int side_pref = 0;
	internal int pv_pref   = 0;
	// below SIDE_MIN_W the sidebar is not docked but shown over the list,
	// on demand (F9, its button) and only until an entry is chosen
	internal bool side_over      = false; // in that mode
	internal bool side_open      = false; // and shown
	internal int  last_w         = 0;
	internal bool dragging       = false;
	internal bool panes_applying = false;
	internal uint panes_tick     = 0;

	// Which panes show, and how wide: percentages of the window, shown only
	// when the window is wide enough unless the user asked for them
	internal void update_panes() {
		if (this.win.side_split == null || this.win.vs == null) return;
		int w = this.win.get_width();
		if (w <= 0) w = this.win.geo.win_w;
		if (w <= 0) return;
		bool side_auto = w >= SIDE_MIN_W;
		bool pv_auto   = w >= PV_MIN_W;
		// what the user chose (show or hide) is kept across resizes; only
		// panes they never touched follow the width

		this.set_side_over(!side_auto);
		bool side = this.side_over ? this.side_open
			: this.side_pref == 1 || (this.side_pref == 0 && side_auto);
		this.win.sidebar.visible = side && !this.win.vs.chrome_hidden && !this.win.sidebar.is_empty();
		if (this.side_over) {
			this.win.side_scrim.visible = this.win.sidebar.visible;
			this.win.sidebar.set_size_request(int.min(280, w * 3 / 4), -1);
		}

		bool pv = this.win.vs.preview != "" && (this.pv_pref == 1 ||
			(this.pv_pref == 0 && pv_auto && this.win.vs.preview_pos != "hidden"));
		var want_o = (this.win.vs.preview_pos == "down" || w < SIDE_MIN_W)
			? Gtk.Orientation.VERTICAL : Gtk.Orientation.HORIZONTAL;
		if (this.win.split_box.orientation != want_o) this.win.split_box.set_orientation(want_o);
		bool was = this.win.preview_pane.visible;
		this.win.preview_pane.set_visible(pv);
		if (pv && !was) this.win.events.schedule_preview();

		// a side of the list with no pane next to it keeps clear of the edge
		bool side_docked = this.win.sidebar.visible && !this.side_over;
		bool pv_right = pv && want_o == Gtk.Orientation.HORIZONTAL;
		this.win.srv.box().margin_start = side_docked ? 0 : EDGE_GAP;
		this.win.srv.box().margin_end = pv_right ? 0 : EDGE_GAP;

		this.win.abar.set_narrow(w < NARROW_W);
		this.win.abar.set_toggle_state("toggle-sidebar", this.win.sidebar.visible);
		this.win.abar.set_toggle_state("toggle-preview", this.win.preview_pane.visible);
		this.apply_pane_sizes();
	}

	internal void apply_pane_sizes() {
		if (this.panes_tick != 0) return;
		this.panes_tick = this.win.side_split.add_tick_callback(() => {
			int w = this.win.side_split.get_width();
			bool vertical = this.win.split_box.orientation == Gtk.Orientation.VERTICAL;
			if (w <= 0 || (this.win.preview_pane.visible && vertical && this.win.split_box.get_height() <= 0)) {
				return GLib.Source.CONTINUE;
			}
			this.panes_tick = 0;
			this.panes_applying = true;
			int side_px = 0;
			if (this.win.sidebar.visible && !this.side_over) {
				int pct = this.win.state != null ? this.win.state.get_int("side-pct", 20) : 20;
				side_px = w * pct / 100;
				if (w < SIDE_MIN_W) side_px = int.max(side_px, w * 45 / 100);
				side_px = side_px.clamp(150, int.max(150, w / 2));
				this.win.side_split.position = side_px;
			}
			if (this.win.preview_pane.visible) {
				if (vertical) {
					int h = this.win.split_box.get_height();
					int pct = this.win.state != null ? this.win.state.get_int("pv-pct-h", 33) : 33;
					int px = (h * pct / 100).clamp(100, int.max(100, h - 120));
					this.win.split_box.position = h - px;
				} else {
					int total = w - side_px;
					int pct = this.win.state != null ? this.win.state.get_int("pv-pct", 32) : 32;
					int px = w * pct / 100;
					px = total - 240 >= 200 ? px.clamp(200, total - 240) : total / 2;
					this.win.split_box.position = total - px;
				}
			}
			this.panes_applying = false;
			return GLib.Source.REMOVE;
		});
	}

	// docks the sidebar in the split, or moves it over the list
	private void set_side_over(bool over) {
		if (over == this.side_over) return;
		this.side_over = over;
		this.side_open = false;
		var sb = this.win.sidebar;
		if (over) {
			this.win.side_split.set_start_child(null);
			sb.add_css_class("side-over");
			sb.halign = Gtk.Align.START;
			this.win.body_ov.add_overlay(sb);
		} else {
			this.win.body_ov.remove_overlay(sb);
			this.win.side_scrim.visible = false;
			sb.remove_css_class("side-over");
			sb.halign = Gtk.Align.FILL;
			sb.set_size_request(-1, -1);
			this.win.side_split.set_start_child(sb);
		}
	}

	internal void side_toggle() {
		if (this.side_over) {
			this.side_open = !this.win.sidebar.visible;
		} else {
			this.side_pref = this.win.sidebar.visible ? -1 : 1;
		}
		this.update_panes();
	}

	// closes the sidebar shown over the list; true if it was open
	internal bool side_close() {
		if (!this.side_over || !this.side_open) return false;
		this.side_open = false;
		this.update_panes();
		return true;
	}

	// a press on a divider: the sizes it ends with are the user's
	internal void watch_drag(Gtk.Paned p) {
		var g = new Gtk.GestureClick();
		g.propagation_phase = Gtk.PropagationPhase.CAPTURE;
		g.pressed.connect((n, x, y) => { this.dragging = true; });
		g.released.connect((n, x, y) => { this.dragging = false; });
		g.stopped.connect(() => { this.dragging = false; });
		p.add_controller(g);
	}

	internal void on_side_moved() {
		if (this.panes_applying || !this.dragging || this.win.state == null || !this.win.sidebar.visible) return;
		int w = this.win.side_split.get_width();
		if (w > 0) this.win.state.set_int("side-pct", (this.win.side_split.position * 100 / w).clamp(8, 50));
	}

	internal void on_split_moved() {
		if (this.panes_applying || !this.dragging || this.win.state == null || !this.win.preview_pane.visible) return;
		if (this.win.split_box.orientation == Gtk.Orientation.VERTICAL) {
			int h = this.win.split_box.get_height();
			if (h > 0) this.win.state.set_int("pv-pct-h", ((h - this.win.split_box.position) * 100 / h).clamp(10, 80));
		} else {
			int w = this.win.side_split.get_width();
			int total = this.win.split_box.get_width();
			if (w > 0 && total > 0) {
				this.win.state.set_int("pv-pct", ((total - this.win.split_box.position) * 100 / w).clamp(10, 70));
			}
		}
	}

	internal void side_begin() {
		this.win.queue.run_ui(() => { this.win.sidebar.clear(); return false; });
	}

	internal void side_line(string line) {
		this.win.queue.run_ui(() => { this.win.sidebar.add_line(line); return false; });
	}

	internal void side_end() {
		this.win.queue.run_ui(() => {
			this.win.sidebar.commit();
			this.win.sidebar.set_active(this.win.vs.side_active);
			this.update_panes();
			return false;
		});
	}
}
