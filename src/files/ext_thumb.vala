// Thumbnails of videos and PDFs, made by outside tools (ffmpeg, pdftoppm)
// and kept in the freedesktop thumbnail cache (~/.cache/thumbnails/large),
// so other programs share them. Called from the icon worker threads only;
// one tool runs at a time so scrolling a folder of videos does not eat the
// machine.

namespace ExternalThumb {

	Mutex tool_lock;

	string cache_dir() {
		return GLib.Path.build_filename(GLib.Environment.get_user_cache_dir(), "thumbnails");
	}

	string md5_of(string uri) {
		return GLib.Checksum.compute_for_string(GLib.ChecksumType.MD5, uri);
	}

	bool have(string tool) {
		return GLib.Environment.find_program_in_path(tool) != null;
	}

	// from the cache of any program, if it is still for this version of the file
	Gdk.Pixbuf? cached(string uri, int64 mtime) {
		string name = md5_of(uri) + ".png";
		foreach (var sub in new string[] { "large", "x-large", "normal" }) {
			string f = GLib.Path.build_filename(cache_dir(), sub, name);
			if (!GLib.FileUtils.test(f, GLib.FileTest.EXISTS)) continue;
			try {
				var pb = new Gdk.Pixbuf.from_file(f);
				string? m = pb.get_option("tEXt::Thumb::MTime");
				if (m == null || m == mtime.to_string()) return pb;
			} catch (GLib.Error e) {}
		}
		return null;
	}

	bool run(string[] argv) {
		try {
			int status;
			GLib.Process.spawn_sync(null, argv, null,
				GLib.SpawnFlags.SEARCH_PATH | GLib.SpawnFlags.STDOUT_TO_DEV_NULL |
				GLib.SpawnFlags.STDERR_TO_DEV_NULL, null, null, null, out status);
			return GLib.Process.check_wait_status(status);
		} catch (GLib.Error e) {
			return false;
		}
	}

	public Gdk.Pixbuf? get(string path, string ct, int64 mtime, int px) {
		string uri = GLib.File.new_for_path(path).get_uri();
		var hit = cached(uri, mtime);
		if (hit != null) return hit;
		bool video = ct.has_prefix("video/");
		string tool = video ? "ffmpeg" : "pdftoppm";
		if (!have(tool)) return null;

		string dir = GLib.Path.build_filename(cache_dir(), "large");
		GLib.DirUtils.create_with_parents(dir, 0700);
		string tmp = GLib.Path.build_filename(dir, "gmenu-%d-%s".printf((int) Posix.getpid(), md5_of(uri)));
		string png = tmp + ".png";
		bool ok = false;
		tool_lock.lock();
		try {
			string guard = have("timeout") ? "timeout" : "";
			if (video) {
				// a frame a few seconds in, the first one for short clips
				foreach (var at in new string[] { "3", "0" }) {
					string[] a = { guard, "15", "ffmpeg", "-v", "error", "-y", "-ss", at, "-i", path,
						"-frames:v", "1", "-vf", "scale=256:256:force_original_aspect_ratio=decrease", png };
					if (guard == "") a = a[2:a.length];
					if (run(a) && GLib.FileUtils.test(png, GLib.FileTest.EXISTS)) { ok = true; break; }
				}
			} else {
				string[] a = { guard, "15", "pdftoppm", "-f", "1", "-l", "1", "-png", "-singlefile",
					"-scale-to", "256", path, tmp };
				if (guard == "") a = a[2:a.length];
				ok = run(a) && GLib.FileUtils.test(png, GLib.FileTest.EXISTS);
			}
		} finally {
			tool_lock.unlock();
		}
		if (!ok) {
			GLib.FileUtils.unlink(png);
			return null;
		}
		try {
			var pb = new Gdk.Pixbuf.from_file(png);
			string final_path = GLib.Path.build_filename(dir, md5_of(uri) + ".png");
			try {
				pb.save(png, "png", "tEXt::Thumb::URI", uri, "tEXt::Thumb::MTime", mtime.to_string());
				GLib.FileUtils.chmod(png, 0600);
				GLib.FileUtils.rename(png, final_path);
			} catch (GLib.Error e) {
				GLib.FileUtils.unlink(png);
			}
			return pb;
		} catch (GLib.Error e) {
			GLib.FileUtils.unlink(png);
			return null;
		}
	}
}
