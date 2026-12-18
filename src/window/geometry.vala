// Window size and position from --dims and --cursor.
class Geometry {
	private GMenuWin win;

	public Geometry(GMenuWin win) {
		this.win = win;
	}

	internal int win_w = 0;
	internal int win_h = 0;

	// Resolves opts.dims (defaulting it first, if still unset) against
	// the current monitor geometry and applies it. Called at build time
	// (before the window is realized, so set_default_size()) and, for a
	// live change, again afterward (so resize() instead, which is what
	// actually moves an already-shown window).
	internal void apply_dims() {
		Gdk.Rectangle geo = this.geometry();
		this.win.ensure_state();
		if (this.win.opts.dims == null && this.win.state != null &&
			this.win.state.get_int("win-w", 0) > 0 && this.win.state.get_int("win-h", 0) > 0) {
			// the size it had when it was last closed
			this.win.opts.dims = "%dx%d".printf(this.win.state.get_int("win-w", 0),
											this.win.state.get_int("win-h", 0));
		}
		if (this.win.opts.dims == null) {
			if (geo.width >= geo.height) {
				this.win.opts.dims = "45%x80%";
			} else {
				this.win.opts.dims = "55%x50%";
			}
		}
		int[] res_dim = this.parse_dims(this.win.opts.dims, geo.width, geo.height);
		this.win_w = res_dim[0];
		this.win_h = res_dim[1];
		this.win.set_default_size(res_dim[0], res_dim[1]);
	}

	internal int parse_dim_value(string s, int geo_dim) {
		if (s.has_suffix("%")) {
			return (int) (float.parse(s[:-1]) * geo_dim / 100);
		} else if (s.has_suffix("i")) {
			return (int) (float.parse(s[:-1]) * this.win.opts.isize);
		} else {
			return int.parse(s);
		}
	}

	internal int parse_dim_token(string token, int geo_dim) {
		if (token.has_prefix("min(") || token.has_prefix("max(")) {
			bool is_min = token.has_prefix("min(");
			string[] parts = token[4:-1].split(",");
			int a = parse_dim_value(parts[0].strip(), geo_dim);
			int b = parse_dim_value(parts[1].strip(), geo_dim);
			return is_min ? int.min(a, b) : int.max(a, b);
		} else {
			return parse_dim_value(token, geo_dim);
		}
	}

	internal int[] parse_dims(string dims, int geo_w, int geo_h) {
		int[] geo_arr = {geo_w, geo_h};
		int[] res_dim = {0, 0};
		string[] d = dims.contains("*") ? dims.split("*") : dims.split("x");
		for (int i = 0; i < 2; ++i) {
			res_dim[i] = parse_dim_token(d[i].strip(), geo_arr[i]);
		}
		return res_dim;
	}

	// The pointer's position on the screen. Only X11 can tell (Wayland
	// hides it from clients); -1, -1 elsewhere.
	internal void cursor_pos(out int x, out int y) {
		x = y = -1;
		var display = Gdk.Display.get_default();
		if (display is Gdk.X11.Display) {
			unowned X.Display xd = ((Gdk.X11.Display) display).get_xdisplay();
			X.Window root, child;
			int rx, ry, wx, wy;
			uint mask;
			if (xd.query_pointer(xd.default_root_window(), out root, out child,
								 out rx, out ry, out wx, out wy, out mask)) {
				x = rx;
				y = ry;
			}
		}
	}

	// The monitor the pointer is on (else the first one)
	internal Gdk.Rectangle geometry() {
		Gdk.Rectangle geo = {0};
		var display = Gdk.Display.get_default();
		var monitors = display.get_monitors();
		int x, y;
		this.cursor_pos(out x, out y);
		for (uint i = 0; i < monitors.get_n_items(); i++) {
			var m = (Gdk.Monitor) monitors.get_item(i);
			Gdk.Rectangle g = m.get_geometry();
			if (i == 0) geo = g;
			if (x >= g.x && x < g.x + g.width && y >= g.y && y < g.y + g.height) {
				geo = g;
				break;
			}
		}
		if (geo.width == 0 || geo.height == 0) {
			geo.width  = 1920;
			geo.height = 1080;
		}
		return geo;
	}
}
