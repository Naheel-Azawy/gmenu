// Named menus a driving program defines (--server): the entries of the
// action bar's dropdowns and of the context menus. Entries can depend on
// what is selected (`when'), run a gmenu action by themselves (`do') and
// show the key that does the same (`key').

class MenuEntry {
	public string id      = "";
	public string label   = "";
	public string icon    = "";
	public string key     = ""; // shown beside the label, an fzf style key name
	public string act     = ""; // a gmenu action to run instead of sending an event
	public string when    = ""; // "one,dir,!ext:zip": every part must hold
	public bool   checked = false;
	public bool   enabled = true;
	public bool   sep     = false;
}

class MenuSet {
	private Gee.HashMap<string, Gee.ArrayList<MenuEntry>> menus =
		new Gee.HashMap<string, Gee.ArrayList<MenuEntry>>();

	public Gee.ArrayList<MenuEntry>? entries(string name) {
		return this.menus.has_key(name) ? this.menus[name] : null;
	}

	public void clear(string name) {
		if (this.menus.has_key(name)) this.menus[name].clear();
	}

	// create or update an entry of a menu, by id
	public void item(Gee.HashMap<string, string> f) {
		if (!f.has_key("menu")) return;
		string m = f["menu"];
		if (!this.menus.has_key(m)) this.menus[m] = new Gee.ArrayList<MenuEntry>();
		var list = this.menus[m];
		string id = f.has_key("id") ? f["id"] : "";
		MenuEntry? e = null;
		foreach (var x in list) if (id != "" && x.id == id) e = x;
		if (e == null) {
			e = new MenuEntry();
			e.id = id;
			list.add(e);
		}
		if (f.has_key("label"))   e.label   = f["label"];
		if (f.has_key("icon"))    e.icon    = f["icon"];
		if (f.has_key("key"))     e.key     = f["key"];
		if (f.has_key("do"))      e.act     = f["do"];
		if (f.has_key("when"))    e.when    = f["when"];
		if (f.has_key("checked")) e.checked = f["checked"] == "true";
		if (f.has_key("enabled")) e.enabled = f["enabled"] != "false";
		if (f.has_key("sep"))     e.sep     = f["sep"] == "true";
	}
}

// Does `when' hold for these items (what the selection is, else the item
// under the cursor)? Parts, separated by commas, all must hold; "!" negates:
//   none one many any   how many items
//   dir file            all are folders / none is
//   image               all are images
//   grid list detail    the layout of the view now
//   ext:a;b             every name ends in .a or .b
bool when_holds(string when, Gee.ArrayList<Item> items, string base_dir, string layout = "") {
	if (when == "") return true;
	foreach (var raw in when.split(",")) {
		string p = raw.strip();
		if (p == "") continue;
		bool neg = p.has_prefix("!");
		if (neg) p = p[1:];
		bool ok = false;
		int n = items.size;
		switch (p) {
		case "none": ok = n == 0; break;
		case "one":  ok = n == 1; break;
		case "many": ok = n > 1;  break;
		case "any":  ok = n >= 1; break;
		case "grid":
		case "list":
		case "detail": ok = layout == p; break;
		case "dir":
		case "file":
		case "image":
			ok = n > 0;
			foreach (var it in items) {
				var fi = FileAttr.info(it, base_dir);
				bool is_dir = FileAttr.is_dir(it, base_dir);
				if (p == "dir"  && !is_dir) ok = false;
				if (p == "file" &&  is_dir) ok = false;
				if (p == "image" && (fi == null || !(fi.get_content_type() ?? "").has_prefix("image/"))) ok = false;
			}
			break;
		default:
			if (p.has_prefix("ext:")) {
				ok = n > 0;
				var exts = p[4:].down().split(";");
				foreach (var it in items) {
					string nm = it.get_value().down();
					bool m = false;
					foreach (var e in exts) {
						if (e != "" && nm.has_suffix("." + e)) m = true;
					}
					if (!m) ok = false;
				}
			}
			break;
		}
		if (ok == neg) return false;
	}
	return true;
}

// "ctrl-shift-n" -> "<Control><Shift>n", for the key shown in a menu
string? accel_for(string key) {
	if (key == "") return null;
	var parts = key.split("-");
	var sb = new StringBuilder();
	for (int i = 0; i < parts.length - 1; i++) {
		switch (parts[i]) {
		case "ctrl":  sb.append("<Control>"); break;
		case "alt":   sb.append("<Alt>");     break;
		case "shift": sb.append("<Shift>");   break;
		default: return null;
		}
	}
	string k = parts[parts.length - 1];
	switch (k) {
	case "enter":  k = "Return";    break;
	case "esc":    k = "Escape";    break;
	case "del":    k = "Delete";    break;
	case "bspace": k = "BackSpace"; break;
	case "space":  k = "space";     break;
	case "up":     k = "Up";        break;
	case "down":   k = "Down";      break;
	case "left":   k = "Left";      break;
	case "right":  k = "Right";     break;
	case "home":   k = "Home";      break;
	case "end":    k = "End";       break;
	case "page-up":   k = "Page_Up";   break;
	case "page-down": k = "Page_Down"; break;
	default:
		if (k.length >= 2 && k[0] == 'f') {
			k = "F" + k[1:];
		} else if (k.length != 1) {
			return null;
		}
		break;
	}
	return sb.str + k;
}
