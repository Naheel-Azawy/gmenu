// Clipboard commands (cmd=clipboard-set, clipboard-get).
class ClipGlue {
	private GMenuWin win;

	public ClipGlue(GMenuWin win) {
		this.win = win;
	}

	// ---- files on the clipboard ----
	internal Gee.ArrayList<string> clip_paths = new Gee.ArrayList<string>();
	internal string                clip_mode  = "copy";

	internal void clip_begin(string mode, bool paths_follow) {
		this.clip_mode = mode;
		this.clip_paths.clear();
		if (!paths_follow) this.clip_end();
	}

	internal void clip_line(string line) {
		if (line != "") this.clip_paths.add(line);
	}

	internal void clip_end() {
		var paths = new Gee.ArrayList<string>();
		paths.add_all(this.clip_paths);
		string mode = this.clip_mode;
		this.win.queue.run_ui(() => {
			Clip.set_files(this.win, mode == "clear" ? "copy" : mode, mode == "clear" ? new Gee.ArrayList<string>() : paths);
			return false;
		});
	}

	internal void clip_get(string id) {
		this.win.queue.run_ui(() => {
			Clip.get_files(this.win, (mode, paths) => {
				var vals = new Gee.ArrayList<string>();
				vals.add(mode);
				vals.add_all(paths);
				this.win.events.send_event("key", "clip:" + id, vals.to_array(), true, false);
			});
			return false;
		});
	}
}
