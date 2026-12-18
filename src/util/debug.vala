// GMENU_TRACE=1: timestamped milestones on stderr (milliseconds since start)
int64 trace_t0 = 0;
void trace(string what) {
	if (trace_t0 == 0) {
		if (Environment.get_variable("GMENU_TRACE") == null) { trace_t0 = -1; return; }
		trace_t0 = GLib.get_monotonic_time();
	}
	if (trace_t0 < 0) return;
	GLib.stderr.printf("[trace %7.1f ms @%.3f] %s\n", (GLib.get_monotonic_time() - trace_t0) / 1000.0, GLib.get_real_time() / 1e6, what);
}

// GMENU_TREE=1: the widget tree of a popup on stderr
void dump_tree(Gtk.Widget w, int depth) {
	var sb = new StringBuilder();
	for (int i = 0; i < depth; i++) sb.append("  ");
	sb.append_printf("%s [%s] %dx%d", w.get_type().name(), string.joinv(".", w.get_css_classes()), w.get_width(), w.get_height());
	GLib.stderr.printf("%s\n", sb.str);
	for (var c = w.get_first_child(); c != null; c = c.get_next_sibling()) dump_tree(c, depth + 1);
}

// GTK on X11 gives a popup (popover, menu) the frame clock of its window, and
// both surfaces end each frame: while a popover is open GDK may warn
// "gdk_frame_timings_submitted() called on submitted frame". It is harmless and
// GTK's own; only that message is dropped, every other one is written as usual.
// (GTK logs structured, so this takes a writer, not g_log_set_handler.)
void quiet_known_gtk_noise() {
	GLib.Log.set_writer_func((level, fields) => {
		foreach (unowned GLib.LogField f in fields) {
			if (f.key == "MESSAGE" && f.length != 0) {
				unowned string msg = (string) f.value;
				if (msg.contains("called on submitted frame")) return GLib.LogWriterOutput.HANDLED;
				break;
			}
		}
		return GLib.Log.writer_default(level, fields);
	});
}
