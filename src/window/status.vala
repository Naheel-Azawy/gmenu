// The status bar line and the empty-list note.
class StatusLine {
	private GMenuWin win;

	public StatusLine(GMenuWin win) {
		this.win = win;
	}

	internal uint         status_timer  = 0;

	internal void schedule_status() {
		if (this.status_timer != 0) return;
		this.status_timer = GLib.Timeout.add(30, () => {
			this.status_timer = 0;
			this.update_status();
			return false;
		});
	}

	// %n shown items, %t all items, %m marked, %c the item under the cursor,
	// %% a percent sign. %?n{text} (also t, m): text only if that count is
	// above zero.
	internal string expand_status(string tpl) {
		var sb = new StringBuilder();

		int shown  = this.win.srv.count_shown();
		int total  = this.win.srv.count_total();
		int marked = this.win.srv.count_marked();
		var cur    = this.win.srv.cursor_item();
		for (int i = 0; i < tpl.length; i++) {
			char c = tpl[i];
			if (c != '%' || i + 1 >= tpl.length) { sb.append_c(c); continue; }
			char k = tpl[++i];
			switch (k) {
			case 'n': sb.append(shown.to_string());  break;
			case 't': sb.append(total.to_string());  break;
			case 'm': sb.append(marked.to_string()); break;
			case 'c': sb.append(cur != null ? cur.get_value() : ""); break;
			case '%': sb.append_c('%'); break;
			case '?':
				if (i + 2 < tpl.length && tpl[i + 2] == '{') {
					char w = tpl[i + 1];
					int close = tpl.index_of_char('}', i + 3);
					if (close < 0) { sb.append("%?"); break; }
					int n = w == 'n' ? shown : w == 't' ? total : w == 'm' ? marked : 0;
					if (n > 0) sb.append(this.expand_status(tpl[i + 3:close]));
					i = close;
				} else {
					sb.append("%?");
				}
				break;
			default:
				sb.append_c('%');
				sb.append_c(k);
				break;
			}
		}
		return sb.str;
	}

	internal void update_empty() {
		if (this.win.empty_note == null || this.win.vs == null) return;
		if (this.win.vs.kind != "items" || this.win.srv.is_filling()) {
			this.win.empty_note.show_note("", "");
			return;
		}
		if (this.win.srv.count_shown() > 0) {
			this.win.empty_note.show_note("", "");
		} else if (this.win.srv.count_total() == 0) {
			this.win.empty_note.show_note(this.win.vs.empty, this.win.vs.empty_icon);
		} else {
			this.win.empty_note.show_note(this.win.vs.empty_filtered != "" ? this.win.vs.empty_filtered : "No matching items", "");
		}
	}

	internal void update_status() {
		this.update_empty();
		if (this.win.statusbar == null || this.win.vs == null) return;
		if (this.win.vs.kind != "items" || this.win.vs.chrome_hidden) {
			this.win.statusbar.show_text("", "");
			return;
		}
		this.win.statusbar.show_text(this.expand_status(this.win.vs.status),
								 this.expand_status(this.win.vs.status_right));
	}
}
