// Events sent to the driver, and the window's own untracked events.
class Events {
	private GMenuWin win;

	public Events(GMenuWin win) {
		this.win = win;
	}

	// What goes out for each user action; nothing more is sent until the
	// driving program starts the next view (see "Server mode" in --help)
	internal void emit(string ev, string key = "-") {
		if (this.win.awaiting || main_ended) return;
		var vals = this.win.srv.collect_values();
		this.send_event(ev, key, vals.to_array(), false);
	}

	// `force': also while an answer to an earlier event is awaited (a
	// dialog is asked for while the view waits for the program)
	// `track' false: an event the driver need not answer with a new view (a
	// job's), so the window does not wait for one
	internal void send_event(string ev, string key, string[] vals, bool force, bool track = true) {
		if (main_ended || (track && this.win.awaiting && !force)) return;
		if (track) this.win.awaiting = true;

		string q = this.win.search_entry != null
			? this.win.search_entry.text.replace("\n", " ") : "";
		var sb = new StringBuilder();
		sb.append_printf("EVENT %s %d %s %d %d\n%s\n",
			ev, this.win.view_id, key, this.win.srv.cursor_index(), vals.length, q);
		foreach (var v in vals) {
			sb.append(v);
			sb.append_c('\n');
		}
		stdout.puts(sb.str);
		stdout.flush();
		if (!track) return;

		// dim the screen if the answer takes a moment
		if (this.win.busy_timer != 0) GLib.Source.remove(this.win.busy_timer);
		this.win.busy_timer = GLib.Timeout.add(300, () => {
			this.win.busy_timer = 0;
			if (this.win.awaiting && this.win.stack != null) this.win.stack.set_opacity(0.55);
			return false;
		});
	}

	internal void job_update(string id, string label, string text, double fraction, bool cancellable) {
		this.win.queue.run_ui(() => {
			if (this.win.jobsbar != null) this.win.jobsbar.update(id, label, text, fraction, cancellable);
			return false;
		});
	}

	internal void job_end(string id) {
		this.win.queue.run_ui(() => {
			if (this.win.jobsbar != null) this.win.jobsbar.finish(id);
			return false;
		});
	}

	// an event the driver did not ask for: the item under the cursor, then
	// the marked items. Needs no answer.
	internal void inject_event(string key) {
		this.win.queue.run_ui(() => {
			if (this.win.vs == null || this.win.vs.kind != "items") return false;
			var vals = new Gee.ArrayList<string>();
			vals.add(this.win.srv.cursor_item() != null ? this.win.srv.cursor_item().get_value() : "");
			this.win.srv.marked_values_into(vals);
			this.send_event("key", key, vals.to_array(), true, false);
			return false;
		});
	}

	// a drop of files: TARGET (empty: the folder shown), then the paths
	internal void dnd_drop(string target, string mode, Gee.ArrayList<string> paths) {
		if (this.win.vs == null || !this.win.vs.dnd || this.win.awaiting) return;
		var vals = new Gee.ArrayList<string>();
		vals.add(target);
		vals.add_all(paths);
		this.send_event("key", "drop:" + mode, vals.to_array(), false);
	}

	internal void marks_push(string value) {
		this.win.queue.run_ui(() => { this.win.pending_marks.add(value); return false; });
	}

	internal bool is_awaiting() {
		return this.win.awaiting;
	}

	// the cursor moved (selection of the flow box changed)
	internal void on_cursor_changed() {
		if (this.win.stack == null) return;
		this.win.status.schedule_status();
		if (this.win.awaiting) return;
		this.schedule_preview();
	}

	internal void schedule_preview() {
		if (this.win.vs.preview == "" || !this.win.preview_pane.visible) return;
		var item = this.win.srv.cursor_item();
		if (item == null) {
			this.win.preview_pane.clear();
			return;
		}
		string cmd = this.win.vs.preview
			.replace("{n}", item.i.to_string())
			.replace("{}",  shell_quote(item.get_value()));
		this.win.preview_pane.request(cmd, this.win.vs.base_dir);
	}
}

// What an event carries after its prefix (a path, a label): escaped so that
// it is one word on the EVENT line
string event_arg(string prefix, string s) {
	return prefix + GLib.Uri.escape_string(s, "/:", true);
}
