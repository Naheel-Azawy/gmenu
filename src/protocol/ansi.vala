// ANSI escape handling: item labels, the header, the preview pane and the
// text pane all receive text a shell script produced (ls --color, git,
// printf '\033[1m...'), so it has to be understood rather than shown raw.
// Only SGR (colors, bold, italic, underline) is interpreted; every other
// escape sequence is dropped.

class AnsiRun {
	public string text      = "";
	public string fg        = "";
	public string bg        = "";
	public bool   bold      = false;
	public bool   italic    = false;
	public bool   underline = false;

	public bool plain() {
		return fg == "" && bg == "" && !bold && !italic && !underline;
	}

	public string key() {
		return "%s|%s|%d%d%d".printf(fg, bg, bold ? 1 : 0, italic ? 1 : 0, underline ? 1 : 0);
	}
}

const string[] ANSI_BASE16 = {
	"#2e3436", "#cc3b3b", "#4e9a06", "#c4a000",
	"#5b8dd9", "#a0679e", "#06989a", "#d3d7cf",
	"#686b68", "#ef5a5a", "#8ae234", "#fce94f",
	"#8cb4ff", "#d38bd0", "#34e2e2", "#ffffff"
};

string ansi_color256(int n) {
	if (n < 0)   return "";
	if (n < 16)  return ANSI_BASE16[n];
	if (n < 232) {
		int v = n - 16;
		int r = v / 36, g = (v / 6) % 6, b = v % 6;
		int[] lv = { 0, 95, 135, 175, 215, 255 };
		return "#%02x%02x%02x".printf(lv[r], lv[g], lv[b]);
	}
	if (n < 256) {
		int l = 8 + (n - 232) * 10;
		return "#%02x%02x%02x".printf(l, l, l);
	}
	return "";
}

private void ansi_apply_sgr(string params, AnsiRun st) {
	string[] p = params.length == 0 ? new string[] { "0" } : params.split(";");
	int[] v = new int[p.length];
	for (int k = 0; k < p.length; k++) {
		v[k] = p[k] == "" ? 0 : int.parse(p[k]);
	}
	for (int k = 0; k < v.length; k++) {
		int c = v[k];
		if (c == 0) {
			st.fg = ""; st.bg = "";
			st.bold = false; st.italic = false; st.underline = false;
		} else if (c == 1)  { st.bold = true;
		} else if (c == 3)  { st.italic = true;
		} else if (c == 4)  { st.underline = true;
		} else if (c == 22) { st.bold = false;
		} else if (c == 23) { st.italic = false;
		} else if (c == 24) { st.underline = false;
		} else if (c >= 30 && c <= 37)   { st.fg = ansi_color256(c - 30);
		} else if (c == 39)              { st.fg = "";
		} else if (c >= 40 && c <= 47)   { st.bg = ansi_color256(c - 40);
		} else if (c == 49)              { st.bg = "";
		} else if (c >= 90 && c <= 97)   { st.fg = ansi_color256(c - 90 + 8);
		} else if (c >= 100 && c <= 107) { st.bg = ansi_color256(c - 100 + 8);
		} else if (c == 38 || c == 48) {
			string col = "";
			if (k + 2 < v.length && v[k + 1] == 5) {
				col = ansi_color256(v[k + 2]);
				k += 2;
			} else if (k + 4 < v.length && v[k + 1] == 2) {
				col = "#%02x%02x%02x".printf(v[k + 2] & 255, v[k + 3] & 255, v[k + 4] & 255);
				k += 4;
			}
			if (c == 38) st.fg = col; else st.bg = col;
		}
	}
}

// Splits `s' into runs of uniformly styled text.
Gee.ArrayList<AnsiRun> ansi_parse(string s) {
	var runs = new Gee.ArrayList<AnsiRun>();
	var st   = new AnsiRun();
	var buf  = new StringBuilder();

	unowned uint8[] d = s.data;
	int n = d.length;
	int i = 0;

	while (i < n) {
		uint8 c = d[i];
		if (c == 0x1b && i + 1 < n) {
			if (d[i + 1] == '[') {
				int j = i + 2;
				while (j < n && (d[j] < 0x40 || d[j] > 0x7e)) j++;
				if (j >= n) break; // truncated sequence
				if (d[j] == 'm') {
					if (buf.len > 0) {
						var r = new AnsiRun();
						r.text = buf.str; r.fg = st.fg; r.bg = st.bg;
						r.bold = st.bold; r.italic = st.italic; r.underline = st.underline;
						runs.add(r);
						buf.truncate(0);
					}
					ansi_apply_sgr(s[i + 2:j], st);
				}
				i = j + 1;
			} else if (d[i + 1] == ']') { // OSC: up to BEL or ST
				int j = i + 2;
				while (j < n && d[j] != 0x07 && !(d[j] == 0x1b && j + 1 < n && d[j + 1] == '\\')) j++;
				i = (j < n && d[j] == 0x1b) ? j + 2 : j + 1;
			} else {
				i += 2;
			}
			continue;
		}
		if (c == '\r') {
			i++;
			continue;
		}
		buf.append_c((char) c);
		i++;
	}
	if (buf.len > 0) {
		var r = new AnsiRun();
		r.text = buf.str; r.fg = st.fg; r.bg = st.bg;
		r.bold = st.bold; r.italic = st.italic; r.underline = st.underline;
		runs.add(r);
	}
	return runs;
}

string ansi_strip(string s) {
	if (s.index_of_char(0x1b) < 0 && s.index_of_char('\r') < 0) return s;
	var sb = new StringBuilder();
	foreach (var r in ansi_parse(s)) sb.append(r.text);
	return sb.str;
}

// For a Gtk.Label with use-markup.
string ansi_to_pango(string s) {
	var sb = new StringBuilder();
	foreach (var r in ansi_parse(s)) {
		string t = Markup.escape_text(r.text);
		if (r.plain()) {
			sb.append(t);
			continue;
		}
		sb.append("<span");
		if (r.fg != "")  sb.append(" foreground=\"" + r.fg + "\"");
		if (r.bg != "")  sb.append(" background=\"" + r.bg + "\"");
		if (r.bold)      sb.append(" weight=\"bold\"");
		if (r.italic)    sb.append(" style=\"italic\"");
		if (r.underline) sb.append(" underline=\"single\"");
		sb.append(">" + t + "</span>");
	}
	return sb.str;
}

// Appends `s' (escapes interpreted) to the end of `buf'.
void ansi_append(Gtk.TextBuffer buf, string s) {
	foreach (var r in ansi_parse(s)) {
		Gtk.TextIter end;
		buf.get_end_iter(out end);
		int off = end.get_offset();
		buf.insert(ref end, r.text, -1);
		if (r.plain()) continue;

		string name = "ansi:" + r.key();
		var tag = buf.tag_table.lookup(name);
		if (tag == null) {
			tag = buf.create_tag(name);
			if (r.fg != "")  tag.set_property("foreground", r.fg);
			if (r.bg != "")  tag.set_property("background", r.bg);
			if (r.bold)      tag.set_property("weight", 700);
			if (r.italic)    tag.set_property("style", Pango.Style.ITALIC);
			if (r.underline) tag.set_property("underline", Pango.Underline.SINGLE);
		}
		Gtk.TextIter a, b;
		buf.get_iter_at_offset(out a, off);
		buf.get_end_iter(out b);
		buf.apply_tag(tag, a, b);
	}
}
