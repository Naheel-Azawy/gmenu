// File attributes shown in detail columns ("@size", "@mtime", "@type",
// "@perm"), read on demand: a row costs one stat when it first appears,
// and nothing is read for items that are never shown (unless a sort needs
// them all).
class FileAttr {
	public static string value_path(string v, string base_dir) {
		return v.has_prefix("/") || base_dir == "" ? v : base_dir + "/" + v;
	}

	private static string full_path(Item it, string base_dir) {
		return value_path(it.get_value(), base_dir);
	}

	public static unowned GLib.FileInfo? info(Item it, string base_dir) {
		if (!it.finfo_tried) {
			it.finfo_tried = true;
			try {
				it.finfo = GLib.File.new_for_path(full_path(it, base_dir)).query_info(
					"standard::size,standard::content-type,standard::type," +
					"time::modified,unix::mode",
					GLib.FileQueryInfoFlags.NOFOLLOW_SYMLINKS);
			} catch (GLib.Error e) {
				it.finfo = null;
			}
		}
		return it.finfo;
	}

	// a folder, or a link to one
	public static bool is_dir(Item it, string base_dir) {
		var fi = info(it, base_dir);
		if (fi == null) return false;
		var t = fi.get_file_type();
		if (t == GLib.FileType.DIRECTORY) return true;
		return t == GLib.FileType.SYMBOLIC_LINK &&
			GLib.FileUtils.test(full_path(it, base_dir), GLib.FileTest.IS_DIR);
	}

	// a number to sort on
	public static double number(Item it, string base_dir, string kind) {
		var fi = info(it, base_dir);
		if (fi == null) return -1;
		switch (kind) {
		case "@size":  return is_dir(it, base_dir) ? -1 : (double) fi.get_size();
		case "@mtime":
			// no time for e.g. a dangling link: sorts first
			var dt = fi.get_modification_date_time();
			return dt == null ? -1 : (double) dt.to_unix();
		default:       return 0;
		}
	}

	// The tooltip of a file: its whole name, type, size (or, for a folder,
	// how many items it holds) and when it was changed. Read on hover only.
	public static string tooltip(Item it, string base_dir) {
		var fi = info(it, base_dir);
		string name = GLib.Path.get_basename(it.get_value());
		if (fi == null) return name;
		var sb = new StringBuilder(name);
		sb.append("\n").append(text(it, base_dir, "@type"));
		if (is_dir(it, base_dir)) {
			int n = count_items(full_path(it, base_dir), 1000);
			if (n >= 0) {
				sb.append(" · ").append(n > 1000 ? "over 1000 items" :
				                         n == 1 ? "1 item" : "%d items".printf(n));
			}
		} else {
			sb.append(" · ").append(text(it, base_dir, "@size"));
		}
		string mt = text(it, base_dir, "@mtime");
		if (mt != "") sb.append("\nModified ").append(mt);
		return sb.str;
	}

	// entries of a folder, up to max + 1; -1 if it can't be read
	private static int count_items(string path, int max) {
		try {
			var en = GLib.File.new_for_path(path).enumerate_children(
				"standard::name", GLib.FileQueryInfoFlags.NONE);
			int n = 0;
			while (en.next_file() != null && n <= max) n++;
			return n;
		} catch (GLib.Error e) {
			return -1;
		}
	}

	public static string text(Item it, string base_dir, string kind) {
		var fi = info(it, base_dir);
		if (fi == null) return "";
		switch (kind) {
		case "@size":
			return is_dir(it, base_dir) ? "" : GLib.format_size(fi.get_size());
		case "@mtime":
			var dt = fi.get_modification_date_time();
			return dt == null ? "" : dt.to_local().format("%Y-%m-%d %H:%M");
		case "@type":
			if (is_dir(it, base_dir)) return "Folder";
			return GLib.ContentType.get_description(fi.get_content_type() ?? "");
		case "@perm":
			uint m = fi.get_attribute_uint32("unix::mode");
			var sb = new StringBuilder();
			string rwx = "rwxrwxrwx";
			for (int i = 0; i < 9; i++) sb.append_c((m & (1 << (8 - i))) != 0 ? rwx[i] : '-');
			return sb.str;
		default:
			return "";
		}
	}
}

// One column of the detail view
class ColSpec {
	public string title = "";
	public string field = "1";    // "N" (1-based) or "@size" ...
	public string kind  = "text"; // text or num
	public int    width = 0;

	public static Gee.ArrayList<ColSpec> parse(string spec) {
		var res = new Gee.ArrayList<ColSpec>();
		foreach (var part in spec.split(";")) {
			if (part.strip() == "") continue;
			var p = part.split(":");
			var c = new ColSpec();
			c.title = p[0];
			if (p.length > 1 && p[1] != "") c.field = p[1];
			if (p.length > 2 && p[2] != "") c.kind = p[2];
			if (p.length > 3) c.width = int.parse(p[3]);
			if (c.field.has_prefix("@") && c.field != "@perm" && c.field != "@type" && p.length <= 2) {
				c.kind = "num";
			}
			res.add(c);
		}
		return res;
	}

	public bool is_attr() {
		return this.field.has_prefix("@");
	}

	public string raw(Item it, string base_dir) {
		if (this.is_attr()) return FileAttr.text(it, base_dir, this.field);
		int k = int.parse(this.field);
		if (it.fields != null) {
			return k >= 1 && k <= it.fields.length ? it.fields[k - 1] : "";
		}
		return k == 1 ? it.name : "";
	}

	// file names the way a file manager orders them: case does not matter and
	// numbers count by value (file2 before file10)
	public static int natural(string x, string y) {
		string kx = x.casefold().collate_key_for_filename();
		string ky = y.casefold().collate_key_for_filename();
		int c = GLib.strcmp(kx, ky);
		return c != 0 ? c : GLib.strcmp(x, y);
	}

	private static int by_name(Item a, Item b) {
		string x = a.fields != null && a.fields.length > 0 ? ansi_strip(a.fields[0]) : a.name;
		string y = b.fields != null && b.fields.length > 0 ? ansi_strip(b.fields[0]) : b.name;
		return natural(x, y);
	}

	public int compare(Item a, Item b, string base_dir) {
		if (this.is_attr() && (this.field == "@size" || this.field == "@mtime")) {
			double x = FileAttr.number(a, base_dir, this.field);
			double y = FileAttr.number(b, base_dir, this.field);
			return x < y ? -1 : (x > y ? 1 : by_name(a, b));
		}
		string s = ansi_strip(this.raw(a, base_dir));
		string t = ansi_strip(this.raw(b, base_dir));
		if (this.kind == "num") {
			double x = double.parse(s);
			double y = double.parse(t);
			return x < y ? -1 : (x > y ? 1 : by_name(a, b));
		}
		int c = natural(s, t);
		return c != 0 || this.field == "1" ? c : by_name(a, b);
	}
}
