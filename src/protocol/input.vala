using Gee;

// Reading stdin: items, `::' lines, raw blocks and the deprecated >>word lines.

// While non-null, stdin lines are not syntax but raw data -- items
// (raw_kind "items") or text (raw_kind "text") -- until one equals this
// sentinel. Only the stdin-reading thread touches these.
string? raw_end  = null;
string? raw_kind = null;

// Deprecated: the "old" special-line syntax, >>word [arg]. Kept working
// exactly as before for compatibility; see frag_push_line() below for its
// replacement. New scripts should use that instead; see --help.
bool parse_push_cmd_line(GMenuWin win, string line) {
	if (!line.has_prefix(">>")) {
		return false;
	}

	string cmd;
	string arg;

	int cmd_end = line.index_of(" ");
	if (cmd_end > 0) {
		cmd = line[2:cmd_end].strip();
		arg = line[cmd_end + 1:].strip();
	} else {
		cmd = line[2:].strip();
		arg = null;
	}

	switch (cmd) {
	case "json":
	case "j": // arg is a json string
		load_json_str(win, arg);
		break;

	case "json-file":
	case "jfile":
		if (arg == null) return false;
		load_json_file(win, arg);
		break;

	case "power": // no arg
		load_power(win);
		break;

	case "desktops": // arg is null or a colons separated string of dirs
		dotdesktop_push_from_dirs(win, arg);
		break;

	case "select":
		win.opts.index = int.parse(arg);
		break;

	default:
		return false;
	}

	return true;
}

// The new special-line syntax:
//
//   [text] :: key=value key2=value2 ...
//
// `text' (optional) becomes the item's name. What follows an unescaped
// `::' is a flat, whitespace-separated list of key=value pairs running
// to the end of the line (no nesting, no commas); a bare key or "a
// quoted one", and a bare word or a quoted string as its value. A bare
// value can contain whitespace unquoted -- frag_read_bare() below only
// stops at a later word that looks like `key='; quote the value (with
// single or double quotes, both work) to disambiguate against that rare
// case, or if it needs to start with a quote character itself. A literal
// `::' inside `text' is written `\::'. Keys matching an Item field
// (name, exec, icon, icon-size, comment, selected, terminal, confirm,
// id, where, feed) set that field, overriding `text' if `name' is also
// given. A non-empty `id' replaces the item previously pushed with that
// same id, in its same position, rather than adding a new one; see
// GMenuWin.push_real(). `where' places the item: "content" (default) in
// the normal, filtered, navigable item area, or "toolbar" as a plain
// button (text and an optional small icon, nothing more) next to the
// search box; see GMenuWin.push_toolbar_item(). `feed' makes launching
// the item feed its value back in as a new line -- through this exact
// same dispatch, recursively -- instead of printing or exec'ing; see
// ItemsContainer.launch_now(). A `cmd' key is a directive instead of an
// item; see frag_dispatch_cmd() for the recognized values. Any other
// key, or any parse error after `::', is treated as "this wasn't this
// syntax after all" and falls back to a plain-text item, the same as an
// unmatched line always has.
//
// Unlike a >>-style or bracket-style marker, "::" is never special to
// any POSIX shell (dash or bash) in any position, quoted or not, so
// these lines never need shell quoting just to survive being echoed.

void frag_apply_item(Item item, Gee.HashMap<string, string> f) {
	if (f.has_key("name"))      item.name     = f["name"];
	if (f.has_key("exec"))      item.exec     = f["exec"];
	if (f.has_key("icon"))      item.icon     = f["icon"];
	if (f.has_key("icon-size")) item.icon_sz  = int.parse(f["icon-size"]);
	if (f.has_key("comment"))   item.comment  = f["comment"];
	if (f.has_key("selected"))  item.selected = f["selected"];
	if (f.has_key("terminal"))  item.terminal = (f["terminal"] == "true");
	if (f.has_key("confirm"))   item.confirm  = (f["confirm"] == "true");
	if (f.has_key("id"))        item.id       = f["id"];
	if (f.has_key("where"))     item.where    = f["where"];
	if (f.has_key("feed"))      item.feed     = f["feed"];
	if (f.has_key("redirect"))  item.redirect = f["redirect"];
}

bool frag_push_line(GMenuWin win, string line) {
	int split = frag_find_split(line);
	if (split < 0) {
		// No unescaped "::": ordinarily let the caller's own plain-text
		// fallback push `line' unchanged. But if it contains an escaped
		// "\::", that still needs unescaping, which the caller's
		// fallback won't do -- handle it here instead.
		if (line.index_of("\\::") < 0) return false;
		win.feed.push(new Item(frag_unescape(line).strip()), true);
		return true;
	}

	string text = frag_unescape(line[0:split]).strip();
	var fields = frag_parse(line[split + 2:]);
	if (fields == null) return false;

	foreach (var key in fields.keys) {
		if (!frag_key_known(key)) return false;
	}

	if (fields.has_key("cmd")) {
		return frag_dispatch_cmd(win, fields);
	}

	var item = new Item(text);
	frag_apply_item(item, fields);
	win.feed.push(item, true);
	return true;
}

int run_dmenu(GMenuWin win) {
	win.build();
	if (win.opts.server && win.opts.aux_path != null) aux_start(win, win.opts.aux_path);

	string line = "";
	while (!stdin.eof() &&
		   (line = stdin.read_line()) != null &&
		   (win.opts.noparse || win.opts.server || raw_end != null || line != "END")) {
		if (raw_end != null) {
			if (line == raw_end) {
				if (raw_kind == "side") win.panes.side_end();
				if (raw_kind == "clip") win.clip.clip_end();
				raw_end = null;
			} else if (raw_kind == "text") {
				win.views.text_append(line);
			} else if (raw_kind == "side") {
				win.panes.side_line(line);
			} else if (raw_kind == "marks") {
				win.events.marks_push(line);
			} else if (raw_kind == "clip") {
				win.clip.clip_line(line);
			} else if (line != "") {
				win.feed.push_raw(line);
			}
			continue;
		}
		// in a session a blank line between commands is nothing
		if (win.opts.server && line == "") continue;
		if (!win.opts.noparse) {
			if (parse_push_cmd_line(win, line)) continue;
			if (frag_push_line(win, line))      continue;
		}
		win.feed.push(new Item(line), true);
	}

	// A server session's driver is gone: so is the session
	if (win.opts.server) {
		main_end();
	}
	return 0;
}
