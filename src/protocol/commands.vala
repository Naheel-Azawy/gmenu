using Gee;

// `:: cmd=NAME ...': what each command does to the window.

// `cmd' takes the place of >>power, >>desktops, >>select, >>json-file, and
// adds two with no >> equivalent (the old syntax predates id-based items
// entirely): delete-all, and delete id=... for one item by id.
// (Old >>json/>>j has no equivalent here because it's no longer needed:
// a plain fragment already sets arbitrary item fields directly. Old
// >>select is now cmd=set index=N, alongside every other option.)
bool frag_dispatch_cmd(GMenuWin win, Gee.HashMap<string, string> f) {
	switch (f["cmd"]) {
	case "power":
		load_power(win);
		return true;

	case "desktops":
		dotdesktop_push_from_dirs(win, f.has_key("dirs") ? f["dirs"] : null);
		return true;

	case "json-file":
		if (!f.has_key("path")) return false;
		load_json_file(win, f["path"]);
		return true;

	case "delete-all":
		win.feed.delete_all();
		return true;

	case "delete":
		if (!f.has_key("id")) return false;
		win.feed.delete_by_id(f["id"]);
		return true;

	// Manual exit for the caller side of --nooneshot: with oneshot's
	// own exit-after-launch suppressed, this is the only remaining way
	// to end the session (short of the user hitting Escape/losing
	// focus). No-op difference under plain --oneshot -- just exits, as
	// launching an item would already have.
	case "exit":
		main_end();
		return true;

	case "set":
		// every other key on this line is an option to change, e.g.
		// `:: cmd=set title="New Title" maxcols=3'; frag_key_known()
		// has already checked each one is in LIVE_SETTABLE (or, for
		// --server's per-view settings, VIEW_KEYS)
		bool any = false;
		foreach (var key in f.keys) {
			if (key == "cmd") continue;
			any = true;
			if (win.opts.server && is_view_key(key)) {
				win.views.view_set(key, f[key]);
			} else if (!win.set_live_opt(key, f[key])) {
				return false;
			}
		}
		return any;

	// ---- --server mode -------------------------------------------------

	case "begin":
		if (!win.opts.server || !f.has_key("view")) return false;
		win.view_begin(int.parse(f["view"]), "items",
			f.has_key("layout") ? f["layout"] : "",
			f.has_key("keep") && f["keep"].contains("query"),
			f.has_key("keep") && f["keep"].contains("items"),
			f.has_key("bindset") ? f["bindset"] : "");
		return true;

	case "commit":
		if (!win.opts.server) return false;
		win.views.view_commit();
		return true;

	case "bind":
		if (!win.opts.server || !f.has_key("key") || !f.has_key("do")) return false;
		win.keys.view_bind(f["key"], f["do"], f.has_key("bindset") ? f["bindset"] : "",
					  f.has_key("when") ? f["when"] : "");
		return true;

	// switches the active named bind set ("" = only the default set)
	case "use-binds":
		if (!win.opts.server) return false;
		win.keys.use_binds(f.has_key("bindset") ? f["bindset"] : "");
		return true;

	case "unbind-all":
		if (!win.opts.server) return false;
		win.keys.view_unbind_all();
		return true;

	case "items-begin":
		if (!win.opts.server || !f.has_key("end")) return false;
		raw_end  = f["end"];
		raw_kind = "items";
		return true;

	case "text-begin":
		if (!win.opts.server || !f.has_key("view") || !f.has_key("end")) return false;
		win.view_begin(int.parse(f["view"]), "text", "", false);
		raw_end  = f["end"];
		raw_kind = "text";
		return true;

	// text view that follows a file other processes append to; `offset'
	// (default: the file's current size) is where it starts reading
	case "text-follow":
		if (!win.opts.server || !f.has_key("view") || !f.has_key("file")) return false;
		int64 off = 0;
		if (f.has_key("offset")) {
			off = int64.parse(f["offset"]);
		} else {
			try {
				off = GLib.File.new_for_path(f["file"])
					.query_info("standard::size", 0).get_size();
			} catch (GLib.Error e) {}
		}
		win.view_begin(int.parse(f["view"]), "text", "", false);
		win.views.text_follow(f["file"], off);
		return true;

	// ---- window chrome (--server) --------------------------------------

	case "tool":
	case "tool-remove":
	case "tool-clear":
	case "menu-item":
	case "menu-clear":
		if (!win.opts.server) return false;
		win.chrome_cmd(f["cmd"], f);
		return true;

	case "choose":
		if (!win.opts.server || !f.has_key("menu")) return false;
		win.popups.choose_cmd(f["menu"], f.has_key("title") ? f["title"] : "",
					   !f.has_key("filter") || f["filter"] != "false",
					   f.has_key("free") && f["free"] == "true",
					   f.has_key("wide") && f["wide"] == "true");
		return true;

	case "popup":
		if (!win.opts.server || !f.has_key("menu")) return false;
		win.popups.popup_cmd(f["menu"], f.has_key("at") ? f["at"] : "center");
		return true;

	case "dialog":
		if (!win.opts.server) return false;
		win.popups.dialog_cmd(f);
		return true;

	case "toast":
		if (!win.opts.server || !f.has_key("text")) return false;
		win.popups.toast_cmd(f["text"], f.has_key("id") ? f["id"] : "",
					  f.has_key("action") ? f["action"] : "",
					  f.has_key("timeout") ? int.parse(f["timeout"]) : 4000);
		return true;

	case "inject":
		if (!win.opts.server || !f.has_key("key")) return false;
		win.events.inject_event(f["key"]);
		return true;

	case "toast-clear":
		if (!win.opts.server) return false;
		win.popups.toast_cmd("", "", "", 0);
		return true;

	// raw lines: the values to mark again once the view is filled
	case "marks-begin":
		if (!win.opts.server || !f.has_key("end")) return false;
		raw_end  = f["end"];
		raw_kind = "marks";
		return true;

	// files on the system clipboard
	case "clipboard-set":
		if (!win.opts.server) return false;
		if (f.has_key("end")) {
			raw_end  = f["end"];
			raw_kind = "clip";
		}
		win.clip.clip_begin(f.has_key("mode") ? f["mode"] : "copy", f.has_key("end"));
		return true;

	case "watch":
		if (!win.opts.server) return false;
		win.watcher.watch_cmd(f.has_key("path") ? f["path"] : "");
		return true;

	case "clipboard-get":
		if (!win.opts.server || !f.has_key("id")) return false;
		win.clip.clip_get(f["id"]);
		return true;

	case "side-begin":
		if (!win.opts.server || !f.has_key("end")) return false;
		win.panes.side_begin();
		raw_end  = f["end"];
		raw_kind = "side";
		return true;

	case "side-clear":
		if (!win.opts.server) return false;
		win.panes.side_begin();
		win.panes.side_end();
		return true;

	default:
		return false;
	}
}
