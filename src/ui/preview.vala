using Gtk;

// The preview pane, the text pane and the text follower.

// The preview next to (or below) the item list: the output of a shell
// command, run asynchronously for the item under the cursor. A request is
// debounced, and starting a new one kills the previous process and drops
// its output, so holding an arrow key down through a big directory never
// queues up work. A line `@@image PATH' in the output shows that image
// (decoded off the main thread, scaled to the pane) above the remaining
// text.
class PreviewPane : Gtk.Box {
	private Gtk.Picture        image;
	private Gtk.TextView       tv;
	private Gtk.ScrolledWindow sc;
	private GLib.Subprocess?   proc  = null;
	private uint               timer = 0;
	private uint               gen   = 0;
	private const int        MAX_OUT = 200000;

	public PreviewPane() {
		Object(orientation: Gtk.Orientation.VERTICAL, spacing: 6);
		this.set_property("name", "preview");

		this.image = new Gtk.Picture();
		this.image.can_shrink = true;
		this.image.content_fit = Gtk.ContentFit.CONTAIN;
		this.image.visible = false;
		box_pack(this, this.image);

		this.tv = new Gtk.TextView();
		this.tv.set_editable(false);
		this.tv.set_cursor_visible(false);
		this.tv.set_monospace(true);
		this.tv.set_wrap_mode(Gtk.WrapMode.WORD_CHAR);
		this.tv.set_left_margin(8);
		this.tv.set_right_margin(8);
		this.sc = new Gtk.ScrolledWindow();
		this.sc.child = this.tv;
		box_pack(this, this.sc, true);
	}

	public void clear() {
		this.cancel();
		this.tv.buffer.set_text("", 0);
		this.image.set_paintable(null);
		this.image.hide();
	}

	private void cancel() {
		if (this.timer != 0) {
			GLib.Source.remove(this.timer);
			this.timer = 0;
		}
		this.gen++;
		if (this.proc != null) {
			this.proc.force_exit();
			this.proc = null;
		}
	}

	public void scroll(bool down) {
		var adj = this.sc.get_vadjustment();
		double step = adj.get_page_size() * 0.8;
		adj.set_value((adj.get_value() + (down ? step : -step)).clamp(
			adj.get_lower(), adj.get_upper() - adj.get_page_size()));
	}

	// Runs `cmd' (through sh, in `cwd', stdin closed) after `delay_ms'
	public void request(string cmd, string cwd, uint delay_ms = 80) {
		this.cancel();
		uint my_gen = this.gen;
		this.timer = GLib.Timeout.add(delay_ms, () => {
			this.timer = 0;
			this.run(cmd, cwd, my_gen);
			return false;
		});
	}

	private void run(string cmd, string cwd, uint my_gen) {
		try {
			var launcher = new GLib.SubprocessLauncher(
				GLib.SubprocessFlags.STDOUT_PIPE | GLib.SubprocessFlags.STDERR_MERGE);
			launcher.take_stdin_fd(Posix.open("/dev/null", Posix.O_RDONLY));
			if (cwd != "") launcher.set_cwd(cwd);
			launcher.set_environ(child_env());
			launcher.setenv("GMENU_PREVIEW_WIDTH",  this.get_width().to_string(),  true);
			launcher.setenv("GMENU_PREVIEW_HEIGHT", this.get_height().to_string(), true);
			var p = launcher.spawnv({ "sh", "-c", cmd });
			this.proc = p;
			p.communicate_async.begin(null, null, (obj, res) => {
				Bytes? out_b = null;
				try {
					Bytes? err_b;
					p.communicate_async.end(res, out out_b, out err_b);
				} catch (Error e) {
					return;
				}
				if (my_gen != this.gen) return; // superseded meanwhile
				this.proc = null;
				this.show_output(out_b);
			});
		} catch (Error e) {
			this.show_text("preview failed: " + e.message);
		}
	}

	private void show_output(Bytes? b) {
		string text = "";
		if (b != null && b.get_size() > 0) {
			var sb = new StringBuilder();
			sb.append_len((string) b.get_data(), (ssize_t) int.min((int) b.get_size(), MAX_OUT));
			text = sb.str.make_valid();
		}

		string? img = null;
		var rest = new StringBuilder();
		foreach (var line in text.split("\n")) {
			if (img == null && line.has_prefix("@@image ")) {
				img = line.substring(8).strip();
			} else {
				rest.append(line).append_c('\n');
			}
		}

		this.show_text(rest.str);
		if (img != null) {
			this.show_image(img);
		} else {
			this.image.set_paintable(null);
			this.image.hide();
		}
	}

	private void show_text(string text) {
		var buf = this.tv.buffer;
		buf.set_text("", 0);
		ansi_append(buf, text);
		this.sc.get_vadjustment().set_value(0);
	}

	private void show_image(string path) {
		int w = int.max(this.get_width() - 16, 64);
		int h = int.max((this.get_height() * 7) / 10, 64);
		uint my_gen = this.gen;
		new Thread<void>("pvimg", () => {
			Gdk.Pixbuf? pb = null;
			try {
				pb = new Gdk.Pixbuf.from_file_at_size(path, w, h);
			} catch (Error e) {
				pb = null;
			}
			GLib.Idle.add(() => {
				if (my_gen == this.gen && pb != null) {
					this.image.set_size_request(pb.width, pb.height);
					this.image.set_paintable(texture_from_pixbuf(pb));
					this.image.show();
				}
				return false;
			});
		});
	}
}

// What `:: cmd=text-begin' shows: a scrolling, monospace pane fed line by
// line while a command runs, for everything fmz used to print on the
// terminal (disk usage, stat, copy progress, errors...). A line starting
// with a carriage return replaces the previous line instead of adding one,
// for progress counters.
class TextPane : Gtk.Box {
	public Gtk.TextView tv;
	private Gtk.ScrolledWindow sc;
	private Gtk.Label hint;
	private int last_line_off = 0;

	public TextPane() {
		Object(orientation: Gtk.Orientation.VERTICAL, spacing: 6);
		this.set_property("name", "textpane");

		this.tv = new Gtk.TextView();
		this.tv.set_editable(false);
		this.tv.set_cursor_visible(false);
		this.tv.set_monospace(true);
		this.tv.set_wrap_mode(Gtk.WrapMode.WORD_CHAR);
		this.tv.set_left_margin(12);
		this.tv.set_right_margin(12);
		this.sc = new Gtk.ScrolledWindow();
		this.sc.child = this.tv;
		box_pack(this, this.sc, true);

		this.hint = new Gtk.Label("Enter or Esc to continue");
		this.hint.set_property("name", "texthint");
		box_pack(this, this.hint, false, 4);
	}

	public void clear() {
		this.tv.buffer.set_text("", 0);
		this.last_line_off = 0;
	}

	public void add_text(string line) {
		var buf = this.tv.buffer;
		bool at_bottom = this.at_bottom();

		string text = line;
		if (text.has_prefix("\r")) {
			Gtk.TextIter a, b;
			buf.get_iter_at_offset(out a, this.last_line_off);
			buf.get_end_iter(out b);
			buf.delete(ref a, ref b);
			text = text.substring(1);
		}
		Gtk.TextIter e;
		buf.get_end_iter(out e);
		this.last_line_off = e.get_offset();
		ansi_append(buf, text + "\n");

		if (at_bottom) {
			GLib.Idle.add(() => {
				var adj = this.sc.get_vadjustment();
				adj.set_value(adj.get_upper() - adj.get_page_size());
				return false;
			});
		}
	}

	private bool at_bottom() {
		var adj = this.sc.get_vadjustment();
		return adj.get_value() + adj.get_page_size() >= adj.get_upper() - 24;
	}
}

// Feeds a TextPane from a regular file that another process appends to
// (fmz points its stdout and stderr at one). Reading by offset instead of
// through a pipe keeps the text ordered with the commands that come over
// stdin: whatever was written before a command was sent is already in the
// file when that command is handled, so `stop()' can read to the end.
//
// A carriage return is a progress-line separator: what follows it replaces
// the line shown so far, as in a terminal.
class TextFollow : Object {
	private TextPane pane;
	private string   path;
	private int64    off;
	private uint8[]  pend         = {};
	private bool     replace_next = false;
	private uint     timer        = 0;

	public TextFollow(TextPane pane, string path, int64 offset) {
		this.pane  = pane;
		this.path  = path;
		this.off   = offset;
		this.timer = GLib.Timeout.add(80, () => {
			this.poll();
			return true;
		});
	}

	// Reads everything written so far and stops following
	public void stop() {
		if (this.timer != 0) {
			GLib.Source.remove(this.timer);
			this.timer = 0;
		}
		this.poll();
		this.flush_tail();
	}

	private void poll() {
		var fs = FileStream.open(this.path, "r");
		if (fs == null) return;
		fs.seek((long) this.off, FileSeek.SET);
		uint8[] buf = new uint8[65536];
		while (true) {
			size_t n = fs.read(buf);
			if (n == 0) break;
			this.off += (int64) n;
			for (size_t i = 0; i < n; i++) this.pend += buf[i];
			this.consume();
		}
	}

	private void consume() {
		int start = 0;
		int i = 0;
		int len = this.pend.length;
		while (i < len) {
			uint8 c = this.pend[i];
			if (c != '\n' && c != '\r') { i++; continue; }

			if (c == '\r') {
				if (i + 1 >= len) break;     // maybe "\r\n": wait for the next byte
				if (this.pend[i + 1] == '\n') {
					// a plain line ending
					this.emit(this.slice(start, i), true);
					i += 2;
					start = i;
					continue;
				}
				this.emit(this.slice(start, i), false);
				i++;
				start = i;
				continue;
			}
			this.emit(this.slice(start, i), true);
			i++;
			start = i;
		}
		if (start > 0) {
			uint8[] rest = {};
			for (int k = start; k < len; k++) rest += this.pend[k];
			this.pend = rest;
		}
	}

	private string slice(int a, int b) {
		var sb = new StringBuilder();
		for (int k = a; k < b; k++) sb.append_c((char) this.pend[k]);
		return sb.str.make_valid();
	}

	// `ends_line': the segment was closed by a newline, else by a carriage
	// return and the next segment replaces it
	private void emit(string text, bool ends_line) {
		if (this.replace_next) {
			// "10%\r20%\n": the newline after a carriage return only moves
			// on, it does not blank what the return was drawing
			if (text != "") this.pane.add_text("\r" + text);
		} else {
			this.pane.add_text(text);
		}
		this.replace_next = !ends_line;
	}

	private void flush_tail() {
		if (this.pend.length > 0) {
			this.emit(this.slice(0, this.pend.length), true);
			this.pend = {};
		}
	}
}
