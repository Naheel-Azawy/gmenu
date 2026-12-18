// Breadcrumb path bar with an editable path entry.
class PathBar : Gtk.Box {
	public signal void navigate(string path);
	public signal void edited(string text);
	public signal void edit_finished();
	public signal void edit_requested(); // a click beside the crumbs
	public signal void dropped(string path, string mode, Gee.ArrayList<string> paths);

	public  string             home = "";
	private string             cur  = "";
	private Gtk.Stack          stack;
	private Gtk.ScrolledWindow sc;
	private Gtk.Box            crumbs;
	private Gtk.Entry          entry;

	public PathBar() {
		Object(orientation: Gtk.Orientation.HORIZONTAL, spacing: 0);
		this.set_property("name", "pathbar");
		this.stack = new Gtk.Stack();
		this.stack.hexpand = true;
		this.append(this.stack);
		this.crumbs = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 0);
		this.sc = new Gtk.ScrolledWindow();
		this.sc.child = this.crumbs;
		this.sc.set_policy(Gtk.PolicyType.EXTERNAL, Gtk.PolicyType.NEVER);
		this.sc.hexpand = true;
		this.stack.add_named(this.sc, "crumbs");

		this.entry = new Gtk.Entry();
		this.entry.set_property("name", "pathentry");
		this.entry.activate.connect(() => {
			string t = this.entry.text;
			this.stop_edit();
			this.edited(t);
		});
		var k = new Gtk.EventControllerKey();
		k.key_pressed.connect((kv, kc, st) => {
			if (kv == Gdk.Key.Escape) {
				this.stop_edit();
				return true;
			}
			return false;
		});
		this.entry.add_controller(k);
		var f = new Gtk.EventControllerFocus();
		f.leave.connect(() => {
			if (this.editing()) this.stop_edit();
		});
		this.entry.add_controller(f);
		this.stack.add_named(this.entry, "edit");

		// a click beside the crumbs edits the path
		var click = new Gtk.GestureClick();
		click.pressed.connect((n, x, y) => {
			var w = this.pick(x, y, Gtk.PickFlags.DEFAULT);
			if (this.stack.get_visible_child_name() == "crumbs" &&
				!(w is Gtk.Button) && !(w is Gtk.Label)) {
				this.edit_requested();
			}
		});
		this.sc.add_controller(click);
	}

	public bool editing() {
		return this.stack.get_visible_child_name() == "edit";
	}

	public void begin_edit() {
		this.entry.text = this.cur;
		this.stack.set_visible_child_name("edit");
		this.entry.grab_focus();
		this.entry.select_region(0, -1);
	}

	private void stop_edit() {
		this.stack.set_visible_child_name("crumbs");
		this.edit_finished();
	}

	public void set_path(string path) {
		this.cur = path;
		for (var c = this.crumbs.get_first_child(); c != null; c = this.crumbs.get_first_child()) {
			this.crumbs.remove(c);
		}
		if (path == "") return;

		// a place that is not a folder ("icon-name|Label" or "Label"): one
		// crumb that goes nowhere
		if (!path.has_prefix("/")) {
			string icon = "", label = path;
			int bar = path.index_of_char('|');
			if (bar > 0) { icon = path[0:bar]; label = path[bar + 1:]; }
			var vb = new Gtk.Button();
			vb.add_css_class("flat");
			vb.add_css_class("crumb");
			vb.add_css_class("current");
			vb.set_can_focus(false);
			var box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 6);
			if (icon != "") box.append(new Gtk.Image.from_icon_name(icon));
			box.append(new Gtk.Label(label));
			vb.set_child(box);
			this.crumbs.append(vb);
			return;
		}

		// the parts, each with the full path it stands for
		string rest = path;
		string acc  = "";

		var names = new Gee.ArrayList<string>();
		var fulls = new Gee.ArrayList<string>();

		string home = this.home.length > 1 && this.home.has_suffix("/")
			? this.home[0:this.home.length - 1] : this.home;
		if (home != "" && (path == home || path.has_prefix(home + "/"))) {
			names.add("");
			fulls.add(home);
			acc  = home;
			rest = path[home.length:];
		} else {
			names.add("/");
			fulls.add("/");
		}
		foreach (var part in rest.split("/")) {
			if (part == "") continue;
			acc = acc == "/" ? "/" + part : acc + "/" + part;
			names.add(part);
			fulls.add(acc);
		}

		for (int i = 0; i < names.size; i++) {
			string full = fulls[i];
			var b = new Gtk.Button();
			b.add_css_class("flat");
			b.add_css_class("crumb");
			if (i == names.size - 1) b.add_css_class("current");
			b.set_can_focus(false);
			if (names[i] == "") {
				var box = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 4);
				box.append(new Gtk.Image.from_icon_name("user-home-symbolic"));
				box.append(new Gtk.Label(GLib.Path.get_basename(home)));
				b.set_child(box);
			} else if (names[i] == "/") {
				b.set_child(new Gtk.Image.from_icon_name("drive-harddisk-symbolic"));
			} else {
				b.set_label(names[i]);
			}
			b.clicked.connect(() => this.navigate(full));
			Dnd.attach(b, null, (m, p) => this.dropped(full, m, p));
			if (i > 0) {
				var sep = new Gtk.Label("/");
				sep.add_css_class("crumb-sep");
				this.crumbs.append(sep);
			}
			this.crumbs.append(b);
		}
		// show the end: the part that matters
		GLib.Idle.add(() => {
			var a = this.sc.hadjustment;
			a.value = a.upper - a.page_size;
			return false;
		}, GLib.Priority.LOW);
	}
}

