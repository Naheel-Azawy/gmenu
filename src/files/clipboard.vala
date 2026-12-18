// Files on the system clipboard (--server).
//
//   :: cmd=clipboard-set mode=copy|cut end=SENT     the paths follow, one per
//   line, up to SENT; no paths (or mode=clear) empties the clipboard
//   :: cmd=clipboard-get id=NAME                    the answer is the event
//   `key clip:NAME' with the values  MODE, PATH, PATH...  (MODE is copy or
//   cut; no values but an empty MODE if there are no files on it)
//
// The clipboard gets three forms, so other programs understand it: a file
// list (text/uri-list), the GNOME/Nautilus/Thunar form with the copy or cut
// mark, and the paths as text. Reading prefers the GNOME form, then a file
// list, then text that is made of paths or file:// URIs.

namespace Clip {

	const string GNOME = "x-special/gnome-copied-files";

	public void set_files(Gtk.Widget w, string mode, Gee.ArrayList<string> paths) {
		var cb = w.get_clipboard();
		if (paths.size == 0) {
			cb.set_content(null);
			return;
		}
		var files = new GLib.File[paths.size];
		var uris = new StringBuilder();
		var txt = new StringBuilder();
		uris.append(mode == "cut" ? "cut" : "copy");
		for (int i = 0; i < paths.size; i++) {
			files[i] = GLib.File.new_for_path(paths[i]);
			uris.append("\n").append(files[i].get_uri());
			if (i > 0) txt.append("\n");
			txt.append(paths[i]);
		}
		var list = new Gdk.FileList.from_array(files);
		var v = GLib.Value(typeof(Gdk.FileList));
		v.set_boxed(list);
		var tv = GLib.Value(typeof(string));
		tv.set_string(txt.str);
		Gdk.ContentProvider[] parts = {
			new Gdk.ContentProvider.for_bytes(GNOME, new GLib.Bytes(uris.str.data)),
			new Gdk.ContentProvider.for_value(v),
			new Gdk.ContentProvider.for_value(tv)
		};
		cb.set_content(new Gdk.ContentProvider.union(parts));
	}

	// MODE\nPATH... as the lines of an event; calls `done' with them
	public delegate void Done(string mode, Gee.ArrayList<string> paths);

	public void get_files(Gtk.Widget w, owned Done done) {
		var cb = w.get_clipboard();
		var fm = cb.formats;
		if (fm.contain_mime_type(GNOME)) {
			cb.read_async.begin({ GNOME }, GLib.Priority.DEFAULT, null, (o, r) => {
				try {
					string mt;
					var s = cb.read_async.end(r, out mt);
					read_all.begin(s, (o2, r2) => {
						string data = read_all.end(r2);
						var lines = data.split("\n");
						string mode = lines.length > 0 && lines[0].strip() == "cut" ? "cut" : "copy";
						var paths = new Gee.ArrayList<string>();
						for (int i = 1; i < lines.length; i++) add_uri(paths, lines[i]);
						if (paths.size > 0) done(mode, paths);
						else done("", new Gee.ArrayList<string>());
					});
				} catch (GLib.Error e) {
					done("", new Gee.ArrayList<string>());
				}
			});
			return;
		}
		if (fm.contain_gtype(typeof(Gdk.FileList))) {
			cb.read_value_async.begin(typeof(Gdk.FileList), GLib.Priority.DEFAULT, null, (o, r) => {
				var paths = new Gee.ArrayList<string>();
				try {
					unowned GLib.Value? v = cb.read_value_async.end(r);
					var list = (Gdk.FileList) v.get_boxed();
					if (list != null) {
						foreach (var f in list.get_files()) {
							string? p = f.get_path();
							if (p != null) paths.add(p);
						}
					}
				} catch (GLib.Error e) {}
				done(paths.size > 0 ? "copy" : "", paths);
			});
			return;
		}
		if (fm.contain_gtype(typeof(string))) {
			cb.read_text_async.begin(null, (o, r) => {
				var paths = new Gee.ArrayList<string>();
				try {
					string? t = cb.read_text_async.end(r);
					if (t != null) {
						bool all = true;
						var tmp = new Gee.ArrayList<string>();
						foreach (var l in t.split("\n")) {
							if (l.strip() == "") continue;
							if (!add_uri(tmp, l)) { all = false; break; }
						}
						if (all) paths.add_all(tmp);
					}
				} catch (GLib.Error e) {}
				done(paths.size > 0 ? "copy" : "", paths);
			});
			return;
		}
		done("", new Gee.ArrayList<string>());
	}

	// a path or a file:// URI of something that exists
	bool add_uri(Gee.ArrayList<string> paths, string line) {
		string l = line.strip();
		if (l == "") return true;
		string? p = null;
		if (l.has_prefix("file://")) p = GLib.File.new_for_uri(l).get_path();
		else if (l.has_prefix("/")) p = l;
		if (p == null) return false;
		if (!GLib.FileUtils.test(p, GLib.FileTest.EXISTS) &&
			!GLib.FileUtils.test(p, GLib.FileTest.IS_SYMLINK)) return false;
		paths.add(p);
		return true;
	}

	// the stream is fed by this same main loop: read without blocking it
	async string read_all(GLib.InputStream s) {
		var sb = new StringBuilder();
		try {
			while (true) {
				var b = yield s.read_bytes_async(4096, GLib.Priority.DEFAULT, null);
				if (b.get_size() == 0) break;
				sb.append_len((string) b.get_data(), (ssize_t) b.get_size());
			}
		} catch (GLib.Error e) {}
		return sb.str;
	}
}
