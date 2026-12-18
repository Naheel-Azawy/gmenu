// Folder watching (cmd=watch).
class Watcher {
	private GMenuWin win;

	public Watcher(GMenuWin win) {
		this.win = win;
	}

	// ---- folder watching: `:: cmd=watch path=DIR' (empty path: stop) ----
	// A change in DIR sends the event `key watch' (like inject: cursor value
	// first, then the marked values; never tracked) once, 400 ms after the
	// last change.
	internal GLib.FileMonitor? monitor = null;
	internal string            watched = "";

	internal uint watch_timer = 0;

	internal void watch_cmd(string path) {
		this.win.queue.run_ui(() => {
			if (path == this.watched) return false;
			this.watched = path;
			if (this.monitor != null) { this.monitor.cancel(); this.monitor = null; }
			if (this.watch_timer != 0) { GLib.Source.remove(this.watch_timer); this.watch_timer = 0; }
			if (path == "") return false;
			try {
				this.monitor = GLib.File.new_for_path(path).monitor_directory(
					GLib.FileMonitorFlags.WATCH_MOVES, null);
				this.monitor.changed.connect((f, o, ev) => {
					if (ev == GLib.FileMonitorEvent.CHANGED ||
						ev == GLib.FileMonitorEvent.PRE_UNMOUNT ||
						ev == GLib.FileMonitorEvent.UNMOUNTED) return;
					if (this.watch_timer != 0) GLib.Source.remove(this.watch_timer);
					this.watch_timer = GLib.Timeout.add(400, () => {
						this.watch_timer = 0;
						this.win.events.inject_event("watch");
						return false;
					});
				});
			} catch (GLib.Error e) {
				this.monitor = null;
			}
			return false;
		});
	}
}
