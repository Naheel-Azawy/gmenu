// The running jobs of a driving program (--server), shown in a bar above the
// status bar: a label, a progress bar, what is being done now and a button to
// cancel. The driver (or a helper process, through --aux) updates a job by id
// with `progress' and removes it with `progress-end'.

class JobRow : Gtk.Box {
	public string id = "";
	private Gtk.Label title;
	private Gtk.Label pct;
	private Gtk.Label detail;
	private Gtk.ProgressBar bar;
	private Gtk.Button stop;
	private uint pulse_id = 0;

	public signal void cancel(string id);

	public JobRow(string id) {
		Object(orientation: Gtk.Orientation.HORIZONTAL, spacing: 10);
		this.id = id;
		this.add_css_class("job-row");

		var col = new Gtk.Box(Gtk.Orientation.VERTICAL, 3);
		col.hexpand = true;
		var top = new Gtk.Box(Gtk.Orientation.HORIZONTAL, 8);
		this.title = new Gtk.Label("");
		this.title.xalign = 0;
		this.title.hexpand = true;
		this.title.ellipsize = Pango.EllipsizeMode.END;
		this.title.add_css_class("job-title");
		this.pct = new Gtk.Label("");
		this.pct.add_css_class("job-pct");
		top.append(this.title);
		top.append(this.pct);
		this.bar = new Gtk.ProgressBar();
		this.bar.add_css_class("job-bar");
		this.detail = new Gtk.Label("");
		this.detail.xalign = 0;
		this.detail.ellipsize = Pango.EllipsizeMode.MIDDLE;
		this.detail.add_css_class("job-detail");
		col.append(top);
		col.append(this.bar);
		col.append(this.detail);
		this.append(col);

		this.stop = new Gtk.Button.from_icon_name("window-close-symbolic");
		this.stop.add_css_class("flat");
		this.stop.add_css_class("gmenu-tool");
		this.stop.valign = Gtk.Align.CENTER;
		this.stop.set_can_focus(false);
		this.stop.set_tooltip_text("Cancel");
		this.stop.clicked.connect(() => this.cancel(this.id));
		this.append(this.stop);
	}

	// fraction < 0: no known end, the bar pulses
	public void update(string label, string text, double fraction, bool cancellable) {
		if (label != "") this.title.set_text(label);
		this.detail.set_text(text);
		this.detail.visible = text != "";
		this.stop.visible = cancellable;
		if (fraction < 0) {
			this.pct.set_text("");
			if (this.pulse_id == 0) {
				this.pulse_id = GLib.Timeout.add(120, () => {
					this.bar.pulse();
					return GLib.Source.CONTINUE;
				});
			}
		} else {
			this.stop_pulse();
			this.bar.fraction = double.min(fraction, 1.0);
			this.pct.set_text("%d%%".printf((int) (double.min(fraction, 1.0) * 100)));
		}
	}

	private void stop_pulse() {
		if (this.pulse_id != 0) {
			GLib.Source.remove(this.pulse_id);
			this.pulse_id = 0;
		}
	}

	public override void dispose() {
		this.stop_pulse();
		base.dispose();
	}
}

class JobsBar : Gtk.Box {
	public signal void cancel(string id);

	private Gtk.Box list;
	private Gtk.ScrolledWindow sc;
	private Gee.HashMap<string, JobRow> rows = new Gee.HashMap<string, JobRow>();

	public JobsBar() {
		Object(orientation: Gtk.Orientation.VERTICAL, spacing: 0);
		this.set_property("name", "jobsbar");
		this.list = new Gtk.Box(Gtk.Orientation.VERTICAL, 8);
		this.sc = new Gtk.ScrolledWindow();
		this.sc.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC);
		this.sc.propagate_natural_height = true;
		this.sc.max_content_height = 190;
		this.sc.child = this.list;
		this.append(this.sc);
		this.visible = false;
	}

	public void update(string id, string label, string text, double fraction, bool cancellable) {
		JobRow? r = this.rows.has_key(id) ? this.rows[id] : null;
		if (r == null) {
			r = new JobRow(id);
			r.cancel.connect((i) => this.cancel(i));
			this.rows[id] = r;
			this.list.append(r);
		}
		r.update(label, text, fraction, cancellable);
		this.visible = true;
	}

	public void finish(string id) {
		if (!this.rows.has_key(id)) return;
		this.list.remove(this.rows[id]);
		this.rows.unset(id);
		this.visible = this.rows.size > 0;
	}
}
