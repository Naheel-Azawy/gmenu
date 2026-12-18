// Menus, dialogs, choice lists and toasts requested by the driver or by keys.
class Popups {
	private GMenuWin win;

	public Popups(GMenuWin win) {
		this.win = win;
	}

	internal MenuSet      menus  = new MenuSet();
	internal DialogLayer? dialog = null;

	internal ChoiceLayer? choice     = null;
	internal OnYesNo?     confirm_cb = null;

	internal ToastLayer?  toast         = null;

	// -1: the action has no on/off state, else 0 or 1
	internal int action_checked(string act) {
		if (act.has_prefix("layout-")) return this.win.layout.current_layout == act[7:] ? 1 : 0;
		if (act == "toggle-preview")   return this.win.preview_pane.visible ? 1 : 0;
		if (act == "toggle-sidebar")   return this.win.sidebar.visible ? 1 : 0;
		if (act.has_prefix("sort:"))   return this.win.srv.details.sort_spec() == act[5:] ? 1 : 0;
		if (act == "sort-reverse")     return this.win.srv.details.sort_spec().has_suffix(":desc") ? 1 : 0;
		return -1;
	}

	// The popup for a named menu, for what is selected now (the marked
	// items, else the one under the cursor); null if nothing is in it.
	internal PopupMenu? build_menu(string name, Gtk.Widget parent, bool force = false) {
		var list = this.menus.entries(name);
		if (list == null || list.size == 0) return null;
		var targets = this.win.srv.target_items();
		var pm = new PopupMenu(parent);
		bool any = false;
		bool want_sep = false;
		foreach (var e in list) {
			if (e.sep) { want_sep = any; continue; }
			if (!when_holds(e.when, targets, this.win.vs.base_dir, this.win.layout.effective_layout())) continue;
			if (want_sep) { pm.add_separator(); want_sep = false; }
			any = true;

			string id    = e.id;
			string act   = e.act;
			string accel = accel_for(e.key);
			VoidFunc fn = () => {
				if (act != "") {
					this.win.keys.run_action(act, "menu");
				} else if (force) {
					this.win.events.send_event("key", "menu:" + id, this.win.srv.collect_values().to_array(), true);
				} else {
					this.win.events.emit("key", "menu:" + id);
				}
			};
			int chk = act != "" ? this.action_checked(act) : -1;
			if (e.checked || chk == 1) {
				pm.add_check(e.label, true, (owned) fn, e.enabled, accel);
			} else {
				pm.add(e.label, (owned) fn, null, e.enabled, e.icon, accel);
			}
		}
		return any ? pm : null;
	}

	// a menu of the action bar, from the keyboard: the card under its button
	internal void open_tool_menu(string name) {
		var w = this.win.abar.menu_button(name);
		if (w == null || !w.get_mapped()) return;
		this.win.open_choice(name, "", true, false, false, w, 0, w.get_height(), true);
	}

	// right click (or the menu key): the menu "ctx" for the items, "ctx-empty"
	// for the space between them
	internal void show_context(bool empty, Gtk.Widget w, double x, double y) {
		if (this.win.awaiting || this.win.vs.kind != "items" || this.choice == null) return;
		this.win.open_choice(empty ? "ctx-empty" : "ctx", "", true, false, false, w, x, y, true);
	}

	// :: cmd=popup menu=NAME [at=cursor|center]: a menu the program asks
	// for. The answer is the entry's key (menu:ID) or menu-cancel:NAME.
	internal void popup_cmd(string name, string at) {
		this.win.queue.run_ui(() => {
			if (this.win.busy_timer != 0) { GLib.Source.remove(this.win.busy_timer); this.win.busy_timer = 0; }
			if (this.win.stack != null) this.win.stack.set_opacity(1.0);
			Gtk.Widget? parent = null;
			double x = 0, y = 0;
			if (at == "cursor" && this.win.srv.rows.cursor_anchor(out parent, out x, out y)) {
				// at the item
			} else {
				parent = this.win.get_child();
				if (parent == null) return false;
				x = parent.get_width() / 2 - 120;
				y = parent.get_height() / 5;
			}
			var pm = this.build_menu(name, parent, true);
			if (pm == null) {
				this.win.events.send_event("key", "menu-cancel:" + name, new string[0], true);
				return false;
			}
			pm.closed.connect(() => {
				// the entry's action may come just after the popup closes
				GLib.Timeout.add(150, () => {
					if (!pm.activated) {
						this.win.events.send_event("key", "menu-cancel:" + name, new string[0], true);
					}
					return false;
				});
			});
			pm.popup_at(x, y);
			return false;
		});
	}

	internal void dialog_cmd(Gee.HashMap<string, string> f) {
		var s = new DialogSpec();

		s.id       = f.has_key("id") ? f["id"] : "";
		s.title    = f.has_key("title") ? f["title"].replace("\\n", "\n") : "";
		s.text     = f.has_key("text") ? f["text"].replace("\\n", "\n") : "";
		s.input    = f.has_key("input") && f["input"] == "true";
		s.password = f.has_key("password") && f["password"] == "true";
		if (f.has_key("value"))       s.value = f["value"];
		if (f.has_key("select"))      s.select = f["select"];
		if (f.has_key("placeholder")) s.placeholder = f["placeholder"];
		if (f.has_key("ok"))          s.ok = f["ok"];
		if (f.has_key("cancel"))      s.cancel = f["cancel"];
		if (f.has_key("buttons"))     s.buttons = f["buttons"].split("|");
		s.danger = f.has_key("danger") && f["danger"] == "true";
		s.mono = f.has_key("mono") && f["mono"] == "true";
		s.wide = f.has_key("wide") && f["wide"] == "true";
		this.win.queue.run_ui(() => {
			this.dialog.show_dialog(s);
			// the view waits for the program: no point in dimming it as well
			if (this.win.busy_timer != 0) { GLib.Source.remove(this.win.busy_timer); this.win.busy_timer = 0; }
			if (this.win.stack != null) this.win.stack.set_opacity(1.0);
			return false;
		});
	}

	// asks before doing something, in this.win window (the classic modes)
	internal void ask_confirm(string title, string ok, owned OnYesNo cb) {
		var spec = new DialogSpec();
		spec.id = "confirm";
		spec.title = title;
		spec.ok = ok;
		spec.danger = true;
		this.confirm_cb = (owned) cb;
		this.dialog.show_dialog(spec);
	}

	// :: cmd=choose menu=NAME [title=T] [filter=true] [free=true] [wide=true]
	internal void choose_cmd(string name, string title, bool filter, bool free, bool wide) {
		this.win.queue.run_ui(() => {
			this.win.open_choice(name, title, filter, free, wide, null, 0, 0, false);
			return false;
		});
	}

	internal void on_choice(string name, MenuEntry e) {
		if (e.act != "") {
			this.win.keys.run_action(e.act, "menu");
		} else {
			this.win.events.send_event("key", "menu:" + e.id, this.win.srv.collect_values().to_array(), true);
		}
	}

	internal void toast_cmd(string text, string id, string action, int timeout_ms) {
		this.win.queue.run_ui(() => {
			if (text == "") this.toast.hide_toast();
			else this.toast.show_toast(text, id, action, timeout_ms);
			return false;
		});
	}
}
