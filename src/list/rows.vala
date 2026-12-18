// Building the rows: the factory for grid and list cells, pointer handling on rows, and icon requests.
class RowFactory {
	private ModelList list;

	public RowFactory(ModelList list) {
		this.list = list;
	}

	internal int cell_w = 0;
	internal int cell_h = 0;

	internal Gee.ArrayList<RowWidget> live_rows = new Gee.ArrayList<RowWidget>();

	// a new factory rebuilds every visible row: list/grid switch, icon size
	internal void relayout_factory() {
		int cur = this.list.cursor_index();
		this.list.view.max_columns = this.list.win.opts.maxcols;
		this.list.view.min_columns = 1;
		bool horiz = this.list.win.opts.horiz;
		var f = new Gtk.SignalListItemFactory();
		f.setup.connect((o) => {
			var li = (Gtk.ListItem) o;
			var row = new RowWidget(li, horiz);
			int isz = this.list.win.opts.isize;
			if (isz > 0) {
				row.img = new Gtk.Image();
				row.img.set_size_request(isz, isz);
				if (horiz) {
					box_pack(row, row.img);
				} else {
					box_pack(row, row.img, true, 5);
				}
			}
			row.lbl.set_max_width_chars(this.list.win.opts.maxlbl);
			if (horiz) {
				row.lbl.set_halign(Gtk.Align.START);
				box_pack(row, row.lbl, true, 10);
			} else {
				row.lbl.set_halign(Gtk.Align.CENTER);
				box_pack(row, row.lbl, true, 5);
			}
			if (this.list.win.opts.center) {
				row.lbl.set_halign(Gtk.Align.CENTER);
				row.lbl.set_justify(Gtk.Justification.CENTER);
			}

			this.attach_click(row);
			li.child = row;
			li.focusable = false;
		});
		f.bind.connect((o) => {
			var li = (Gtk.ListItem) o;
			var row = (RowWidget) li.child;
			var it = (Item) li.item;
			row.item = it;
			this.live_rows.add(row);
			if (it.markup != null) {
				row.lbl.set_markup(it.markup);
			} else {
				row.lbl.set_text(it.name);
			}
			this.paint_cursor(row, it);
			row.notify_id = it.notify["is-cursor"].connect(() => this.paint_cursor(row, it));
			this.request_icon(row, it, this.list.win.opts.isize);
			if (this.cell_w == 0 || this.cell_h == 0) this.measure_later(row);
		});
		f.unbind.connect((o) => this.unbind_row((Gtk.ListItem) o));
		this.list.view.factory = f;
		this.list.lview.factory = f;
		if (cur >= 0) {
			GLib.Timeout.add(60, () => {
				this.list.scroll_to_cursor();
				return false;
			});
		}
		this.cell_w = 0;
		this.cell_h = 0;
	}

	// a click puts the cursor there (the selection model does the rest:
	// select, ctrl-toggle, shift-range)
	// classic modes: hover selects (single mode), a click launches, an
	// item with a desktop file has its own right-click menu, tooltips
	internal void attach_classic(RowWidget row) {
		if (!this.list.win.opts.multi) row.set_cursor_from_name("pointer");
		var motion = new Gtk.EventControllerMotion();
		motion.motion.connect((x, y) => {
			if (row.item == null) return;
			// scrolling or moving the cursor by key slides rows under a
			// still pointer and makes GTK report motion: only a pointer
			// that really moved (in window coordinates) may take the cursor; the
			// first report only records where it is
			var win = this.list.win;
			Graphene.Point at;
			if (!row.compute_point(win, Graphene.Point() { x = (float) x, y = (float) y }, out at)) return;
			bool moved = win.hover_x >= 0 && at.x != (float) win.hover_x || at.y != (float) win.hover_y;
			win.hover_x = at.x;
			win.hover_y = at.y;
			if (!moved) return;
			if (!this.list.win.opts.notooltip && row.get_tooltip_text() == null) {
				row.set_tooltip_text(row.item.tooltip_text());
			}
			if (!this.list.win.opts.multi && row.item != this.list.cursor && !this.list.win.events.is_awaiting()) {
				this.list.set_cursor(row.item, false);
			}
		});
		row.add_controller(motion);

		var click = new Gtk.GestureClick();
		click.button = 1;
		click.propagation_phase = Gtk.PropagationPhase.BUBBLE;
		click.released.connect((n, x, y) => {
			if (this.list.win.opts.multi || row.item == null) return;
			if (n == 1) this.list.win.launch_cursor();
		});
		row.add_controller(click);

		var rc = new Gtk.GestureClick();
		rc.button = 3;
		rc.propagation_phase = Gtk.PropagationPhase.CAPTURE;
		rc.pressed.connect((n, x, y) => {
			if (row.item == null || row.item.desktop_file == null) return;
			rc.set_state(Gtk.EventSequenceState.CLAIMED);
			row.item.on_right_click(row, x, y);
		});
		row.add_controller(rc);
	}

	internal void attach_dnd(RowWidget row) {
		row.ds = Dnd.source(row, () => {
			var res = new Gee.ArrayList<string>();
			if (!this.list.win.vs.dnd || row.item == null) return res;
			var vals = new Gee.ArrayList<string>();
			if (row.item.marked) this.list.marked_values_into(vals);
			else vals.add(row.item.get_value());
			foreach (var v in vals) res.add(FileAttr.value_path(v, this.list.win.vs.base_dir));
			return res;
		}, () => {
			// dragging an unmarked row: it becomes the one selected
			if (this.list.win.vs.dnd && row.item != null && !row.item.marked) this.list.set_cursor(row.item, false);
		});
		Dnd.attach(row, () => this.list.win.vs.dnd && row.item != null &&
					FileAttr.is_dir(row.item, this.list.win.vs.base_dir), (m, p) => {
			if (row.item == null) return;
			string target = FileAttr.value_path(row.item.get_value(), this.list.win.vs.base_dir);
			p.remove(target); // a folder dragged along with others is not dropped on itself
			if (p.size > 0) this.list.win.events.dnd_drop(target, m, p);
		});
	}

	internal void attach_click(RowWidget row) {
		this.attach_dnd(row);
		if (!this.list.win.opts.server) {
			this.attach_classic(row);
		} else if (!this.list.win.opts.notooltip) {
			this.attach_tooltip(row);
		}
		var click = new Gtk.GestureClick();
		click.button = 1;
		click.propagation_phase = Gtk.PropagationPhase.CAPTURE;
		click.pressed.connect((n, x, y) => {
			// in a view of files only the icon and the name take the item:
			// a press beside them neither drags nor selects it, so a drag
			// from there draws the selection rectangle
			bool hit = !this.list.win.vs.dnd || this.on_item(row, x, y);
			this.press_on_item(row, hit);
			if (!hit) return;
			if (row.item != null && !this.list.win.events.is_awaiting()) {
				this.list.set_cursor(row.item, false);
			}
			// the entry keeps the keyboard
			GLib.Idle.add(() => {
				this.list.win.search.keep_focus();
				return false;
			});
		});
		click.released.connect((n, x, y) => {
			// a click beside every item clears the selection, as in a
			// file manager (ctrl and shift keep it)
			var st = click.get_current_event_state();
			if (!row.li.selectable && n == 1 &&
				(st & (Gdk.ModifierType.CONTROL_MASK | Gdk.ModifierType.SHIFT_MASK)) == 0) {
				this.list.clear_marks();
			}
			this.press_on_item(row, true);
		});
		click.stopped.connect(() => {
			// after the rectangle has been drawn (it reads the items as
			// they are while it runs)
			GLib.Idle.add(() => {
				this.press_on_item(row, true);
				return false;
			});
		});
		row.add_controller(click);

		var rc = new Gtk.GestureClick();
		rc.button = 3;
		rc.propagation_phase = Gtk.PropagationPhase.CAPTURE;
		rc.pressed.connect((n, x, y) => {
			if (!this.list.win.opts.server) return;
			if (row.item == null || this.list.win.events.is_awaiting()) return;
			this.list.ctx_hit = GLib.get_monotonic_time();
			this.right_click_select(row.item);
			this.list.win.popups.show_context(false, row, x, y);
		});
		row.add_controller(rc);
	}

	// server mode: a file describes itself, any other item shows its
	// comment, if it has one. Worked out once per item, on hover
	internal void attach_tooltip(RowWidget row) {
		row.has_tooltip = true;
		row.query_tooltip.connect((x, y, kb, tt) => {
			var it = row.item;
			if (it == null) return false;
			if (it.tip == null) {
				if (this.list.win.vs.fileicons) {
					it.tip = FileAttr.tooltip(it, this.list.win.vs.base_dir);
				} else if (it.comment != null && it.comment != "") {
					it.tip = it.name + "\n" + it.comment;
				} else {
					it.tip = "";
				}
			}
			if (it.tip == "") return false;
			tt.set_text(it.tip);
			return true;
		});
	}

	// Whether (x, y) of `row' is on what shows the item: its name or its
	// icon (the icon is drawn centred in a slot that may be larger)
	internal bool on_item(RowWidget row, double x, double y) {
		var p = Graphene.Point() { x = (float) x, y = (float) y };
		Graphene.Rect r = Graphene.Rect.zero();
		const float PAD = 4;
		if (row.lbl.get_visible() && row.lbl.compute_bounds(row, out r)) {
			var t = Graphene.Rect().init(r.origin.x - PAD, r.origin.y - PAD,
				r.size.width + 2 * PAD, r.size.height + 2 * PAD);
			if (t.contains_point(p)) return true;
		}
		if (row.img != null && row.img.compute_bounds(row, out r)) {
			float s = row.img.pixel_size > 0 ? row.img.pixel_size
			                                  : float.min(r.size.width, r.size.height);
			float cx = r.origin.x + r.size.width / 2;
			float cy = r.origin.y + r.size.height / 2;
			var icon = Graphene.Rect().init(cx - s / 2 - PAD, cy - s / 2 - PAD, s + 2 * PAD, s + 2 * PAD);
			if (icon.contains_point(p)) return true;
		}
		return false;
	}

	// While a press is beside the item, the row neither starts a drag nor
	// lets GTK select it
	internal void press_on_item(RowWidget row, bool on) {
		if (row.ds != null) {
			row.ds.propagation_phase = on ? Gtk.PropagationPhase.BUBBLE : Gtk.PropagationPhase.NONE;
		}
		row.li.selectable = on;
	}

	// right click: a marked item keeps the marks, any other becomes the selection
	internal void right_click_select(Item it) {
		if (!it.marked) {
			this.list.clear_marks();
			var ms = this.list.sel as Gtk.MultiSelection;
			int p = this.list.pos_of(it);
			if (ms != null && p >= 0) ms.select_item(p, true);
		}
		this.list.set_cursor(it, false);
	}

	// where the menu key puts its menu: the item under the cursor
	internal bool cursor_anchor(out Gtk.Widget? w, out double x, out double y) {
		w = null; x = 0; y = 0;
		if (this.list.cursor == null) return false;
		foreach (var row in this.live_rows) {
			if (row.item == this.list.cursor) {
				w = row; x = row.get_width() / 2; y = row.get_height() / 2;
				return true;
			}
		}
		return false;
	}

	// the menu key: at the item under the cursor
	internal void cursor_context() {
		if (this.list.cursor == null) return;
		foreach (var row in this.live_rows) {
			if (row.item == this.list.cursor) {
				this.list.win.popups.show_context(false, row, row.get_width() / 2, row.get_height() / 2);
				return;
			}
		}
	}

	internal void unbind_row(Gtk.ListItem li) {
		var row = (RowWidget) li.child;
		this.live_rows.remove(row);
		if (row.item != null && row.notify_id != 0) {
			SignalHandler.disconnect(row.item, row.notify_id);
		}
		row.notify_id = 0;
		row.item = null;
		if (row.img != null) IconLoader.bump_gen(row.img);
	}

	internal void paint_cursor(RowWidget row, Item it) {
		if (it.is_cursor) row.add_css_class("cursor"); else row.remove_css_class("cursor");
		// classic modes: an item can show a second line while it is the cursor
		if (!this.list.win.opts.server && it.selected != null && it.selected != "" && it.markup == null) {
			row.lbl.set_text(it.is_cursor ? it.name + "\n" + it.selected : it.name);
		}
	}

	internal void request_icon(RowWidget row, Item it, int default_size) {
		if (row.img == null) return;
		int isz = it.icon_sz > 0 ? it.icon_sz : default_size;
		uint g = IconLoader.bump_gen(row.img);
		row.img.clear();
		if (it.icon == "" && this.list.win.vs.fileicons) {
			string v = it.get_value();
			string b = this.list.win.vs.base_dir;
			string path = v.has_prefix("/") || b == "" ? v : b + "/" + v;
			this.list.win.icons.request_file(row.img, path, isz, g, this.list.win.vs.thumbs);
		} else if (it.icon != "") {
			this.list.win.icons.request(row.img, it.icon, isz, false, g);
		}
	}

	// the cell size, once a row has been laid out (arrow keys need it)
	internal void measure_later(RowWidget row) {
		GLib.Timeout.add(50, () => {
			var p = row.get_parent();
			if (p != null && p.get_width() > 0) {
				this.cell_w = p.get_width();
				this.cell_h = p.get_height();
				return false;
			}
			return this.cell_w == 0;
		});
	}
}
