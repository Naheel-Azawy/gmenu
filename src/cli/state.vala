// Small persistent key/value store for window state (pane sizes, window
// size, ...), one JSON file per --state-key under $XDG_STATE_HOME/gmenu/.
// Generic: any program driving gmenu picks a key and gets its layout back
// the next time it starts a session with the same key.
class StateStore : Object {
	private string      path;
	private Json.Object data;
	private uint        timer = 0;

	public StateStore(string key) {
		var safe = new StringBuilder();
		foreach (char c in key.to_utf8()) {
			safe.append_c(c.isalnum() || c == '.' || c == '-' || c == '_' ? c : '_');
		}
		var dir = GLib.Path.build_filename(GLib.Environment.get_user_state_dir(), "gmenu");
		this.path = GLib.Path.build_filename(dir, safe.str + ".json");
		this.data = new Json.Object();
		try {
			var p = new Json.Parser();
			p.load_from_file(this.path);
			var root = p.get_root();
			if (root != null && root.get_node_type() == Json.NodeType.OBJECT) {
				this.data = root.get_object();
			}
		} catch (Error e) {
			// no state yet, or unreadable: start empty
		}
	}

	public int get_int(string name, int def) {
		if (!this.data.has_member(name)) return def;
		return (int) this.data.get_int_member(name);
	}

	public void set_int(string name, int v) {
		if (this.data.has_member(name) && this.data.get_int_member(name) == v) return;
		this.data.set_int_member(name, v);
		if (this.timer == 0) {
			this.timer = GLib.Timeout.add(500, () => {
				this.timer = 0;
				this.flush();
				return false;
			});
		}
	}

	public void flush() {
		if (this.timer != 0) {
			GLib.Source.remove(this.timer);
			this.timer = 0;
		}
		try {
			DirUtils.create_with_parents(GLib.Path.get_dirname(this.path), 0755);
			var n = new Json.Node(Json.NodeType.OBJECT);
			n.set_object(this.data);
			var g = new Json.Generator();
			g.pretty = true;
			g.set_root(n);
			g.to_file(this.path);
		} catch (Error e) {
			warning("state: %s", e.message);
		}
	}
}
