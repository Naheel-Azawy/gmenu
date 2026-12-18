// Drag and drop of files (--server, view key `dnd=files').
//
// Rows of the list drag the marked items (or the one under the pointer) as
// a file list, which other programs understand too. A drop on a folder row,
// a crumb of the path bar, an entry of the sidebar or the empty list
// sends the event
//
//     key drop:copy | drop:move      values: TARGET, PATH, PATH...
//
// TARGET is the full path of the folder row or crumb, the value of the
// sidebar entry, or empty for "the folder that is shown". The mode is copy
// when Ctrl is held (or the source offers nothing else), else move. Drops
// from other programs arrive the same way.

namespace Dnd {

	public delegate void DropCb(string mode, Gee.ArrayList<string> paths);

	// the paths of a dropped value
	public Gee.ArrayList<string> paths_of(GLib.Value v) {
		var res = new Gee.ArrayList<string>();
		var list = (Gdk.FileList?) v.get_boxed();
		if (list == null) return res;
		foreach (var f in list.get_files()) {
			string? p = f.get_path();
			if (p != null) res.add(p);
		}
		return res;
	}

	public string mode_of(Gtk.DropTarget t) {
		var drop = t.get_current_drop();
		bool can_move = drop == null || (drop.get_actions() & Gdk.DragAction.MOVE) != 0;
		bool ctrl = false;
		var seat = Gdk.Display.get_default().get_default_seat();
		if (seat != null && seat.get_keyboard() != null) {
			ctrl = (seat.get_keyboard().get_modifier_state() & Gdk.ModifierType.CONTROL_MASK) != 0;
		}
		return !can_move || ctrl ? "copy" : "move";
	}

	// A drop target on `w'. `accept' (may be null) says whether the widget
	// takes drops now; `cb' gets the mode and the paths. The widget gets the
	// css class `drop-hover' while something is over it.
	public delegate bool AcceptFn();

	public Gtk.DropTarget attach(Gtk.Widget w, owned AcceptFn? accept, owned DropCb cb) {
		var t = new Gtk.DropTarget(typeof(Gdk.FileList), Gdk.DragAction.COPY | Gdk.DragAction.MOVE);
		t.propagation_phase = Gtk.PropagationPhase.BUBBLE;
		t.accept.connect((d) => accept == null || accept());
		t.enter.connect((x, y) => {
			w.add_css_class("drop-hover");
			return t.get_current_drop() != null && (t.get_current_drop().get_actions() & Gdk.DragAction.MOVE) != 0
				? Gdk.DragAction.MOVE : Gdk.DragAction.COPY;
		});
		t.leave.connect(() => w.remove_css_class("drop-hover"));
		t.drop.connect((v, x, y) => {
			w.remove_css_class("drop-hover");
			var paths = paths_of(v);
			if (paths.size == 0) return false;
			cb(mode_of(t), paths);
			return true;
		});
		w.add_controller(t);
		return t;
	}

	// A drag source on `w' that offers the paths `get' returns.
	public delegate Gee.ArrayList<string> PathsFn();
	public delegate void BeginFn();

	public Gtk.DragSource source(Gtk.Widget w, owned PathsFn get, owned BeginFn? begin) {
		var ds = new Gtk.DragSource();
		ds.actions = Gdk.DragAction.COPY | Gdk.DragAction.MOVE;
		ds.prepare.connect((x, y) => {
			if (begin != null) begin();
			var paths = get();
			if (paths.size == 0) return null;
			var files = new GLib.File[paths.size];
			var txt = new StringBuilder();
			for (int i = 0; i < paths.size; i++) {
				files[i] = GLib.File.new_for_path(paths[i]);
				if (i > 0) txt.append("\n");
				txt.append(paths[i]);
			}
			var v = GLib.Value(typeof(Gdk.FileList));
			v.set_boxed(new Gdk.FileList.from_array(files));
			var tv = GLib.Value(typeof(string));
			tv.set_string(txt.str);
			Gdk.ContentProvider[] parts = {
				new Gdk.ContentProvider.for_value(v),
				new Gdk.ContentProvider.for_value(tv)
			};
			return new Gdk.ContentProvider.union(parts);
		});
		ds.drag_begin.connect((d) => {
			var pt = new Gtk.WidgetPaintable(w);
			Gtk.DragIcon.set_from_paintable(d, pt, 8, 8);
		});
		w.add_controller(ds);
		return ds;
	}
}
