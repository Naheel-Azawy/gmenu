using Gee;

// The line syntax: which keys exist, and how a `:: key=value' line is split and parsed.

const string[] FRAG_ITEM_KEYS = {
	"name", "exec", "icon", "icon-size", "comment", "selected",
	"terminal", "confirm", "id", "where", "feed", "redirect"
};
const string[] FRAG_CMD_KEYS = {
	"cmd", "dirs", "path",
	// --server: begin/bind/items-begin/text-begin
	"view", "keep", "layout", "key", "do", "end", "file", "offset", "bindset",
	// toolbar / menus
	"icon", "label", "tooltip", "side", "kind", "active", "enabled", "menu",
	"checked", "sep", "when",
	// dialog / toast
	"title", "text", "input", "password", "value", "select", "placeholder", "ok",
	"cancel", "buttons", "danger", "timeout", "action", "at", "narrow", "filter", "free", "mono", "wide",
	// clipboard
	"mode", "id"
};

// What `cmd=set' changes per view in --server mode (ViewState), rather
// than a command-line option (LIVE_SETTABLE)
const string[] VIEW_KEYS = {
	"prompt", "header", "query", "preview", "preview-pos",
	"base", "fileicons", "multi", "index", "focus", "delim", "columns",
	"display-field", "value-field", "group-field", "sort", "sort-default", "thumbs", "dnd",
	"path", "path-home", "path-card", "status", "status-right", "side-active", "chrome", "layout-button",
	"empty", "empty-filtered", "empty-icon"
};

bool is_view_key(string key) {
	foreach (var k in VIEW_KEYS) if (k == key) return true;
	return false;
}

bool frag_key_known(string key) {
	foreach (var k in FRAG_ITEM_KEYS) if (k == key) return true;
	foreach (var k in FRAG_CMD_KEYS)  if (k == key) return true;
	// cmd=set's own keys, e.g. "title" in `:: cmd=set title="New Title"';
	// LIVE_SETTABLE (opts.vala) is the one place that list is defined
	foreach (var k in LIVE_SETTABLE)  if (k == key) return true;
	foreach (var k in VIEW_KEYS)      if (k == key) return true;
	return false;
}

// First unescaped "::" in `line', or -1 if none. "\::" doesn't count, so
// that literal "::" can appear in `text'.
int frag_find_split(string line) {
	int i = 0;
	while (true) {
		int idx = line.index_of("::", i);
		if (idx < 0) return -1;
		if (idx > 0 && line[idx - 1] == '\\') {
			i = idx + 2;
			continue;
		}
		return idx;
	}
}

string frag_unescape(string text) {
	return text.replace("\\::", "::");
}

// `frag[i]' is the opening quote (' or "); on success, returns the
// unescaped content and leaves `i' just past the closing quote. Null on
// an unterminated string.
string? frag_parse_quoted(string frag, ref int i) {
	int len = frag.length;
	char q = frag[i];
	i++; // opening quote
	var sb = new StringBuilder();
	while (i < len && frag[i] != q) {
		if (frag[i] == '\\' && i + 1 < len && (frag[i + 1] == q || frag[i + 1] == '\\')) {
			i++;
		}
		sb.append_c(frag[i]);
		i++;
	}
	if (i >= len) return null; // unterminated
	i++; // closing quote
	return sb.str;
}

// True if `frag' has what looks like the start of a new "identifier="
// key at `pos' -- the same character rules frag_parse() itself uses for
// a bare key. frag_read_bare() below uses this to tell an unquoted
// value's own embedded whitespace apart from the boundary before the
// next key=value pair.
bool frag_looks_like_key(string frag, int pos) {
	int len = frag.length;
	int i = pos;
	if (i >= len || !(frag[i].isalpha() || frag[i] == '_')) return false;
	i++;
	while (i < len && (frag[i].isalnum() || frag[i] == '_' || frag[i] == '-')) i++;
	return i < len && frag[i] == '=';
}

// Reads a bare (unquoted) token. Ordinarily this would just run to the
// next whitespace -- but a run of whitespace only ends the value here if
// what follows it looks like the start of another key=value pair (see
// frag_looks_like_key() above); otherwise that whitespace is folded into
// the value and reading carries on, all the way to end of line if
// nothing later ever does look like a key. This is what lets an
// unquoted value with spaces in it -- e.g. a file path a producer
// script passed through without thinking to quote it -- still read as
// one value instead of gmenu falling back to plain text over it, as
// long as no later word in it happens to be exactly "identifier=".
// A value that's genuinely ambiguous against that (rare in practice --
// most values, paths included, don't contain "word=") still needs
// explicit "..." or '...' quoting, same as ever.
string frag_read_bare(string frag, ref int i) {
	int len = frag.length;
	int start = i;
	int last_nonspace = i;
	while (i < len) {
		if (frag[i].isspace()) {
			int j = i;
			while (j < len && frag[j].isspace()) j++;
			if (j >= len || frag_looks_like_key(frag, j)) {
				break;
			}
			i = j;
		} else {
			i++;
			last_nonspace = i;
		}
	}
	return frag[start:last_nonspace];
}

// Parses a flat "key=value key2=value2 ..." list running to the end of
// `frag' (everything after the "::"). Every value comes back as its
// literal text (a caller wanting an int or a bool parses it from that);
// null on any syntax error.
Gee.HashMap<string, string>? frag_parse(string frag) {
	var result = new Gee.HashMap<string, string>();
	int i = 0;
	int len = frag.length;

	while (true) {
		while (i < len && frag[i].isspace()) i++;
		if (i >= len) return result; // clean end of line

		string key;
		if (frag[i] == '"' || frag[i] == '\'') {
			key = frag_parse_quoted(frag, ref i);
			if (key == null) return null;
		} else {
			int start = i;
			if (i < len && (frag[i].isalpha() || frag[i] == '_')) {
				i++;
				while (i < len && (frag[i].isalnum() || frag[i] == '_' || frag[i] == '-')) i++;
			}
			if (i == start) return null; // not a valid bare key
			key = frag[start:i];
		}

		if (i >= len || frag[i] != '=') return null;
		i++;
		if (i >= len) return null;

		string val;
		if (frag[i] == '"' || frag[i] == '\'') {
			val = frag_parse_quoted(frag, ref i);
			if (val == null) return null;
		} else {
			val = frag_read_bare(frag, ref i);
			if (val == "") return null;
		}

		// a pair must be followed by whitespace or end of line; catches
		// e.g. a quoted value with trailing garbage stuck right after it
		if (i < len && !frag[i].isspace()) return null;

		result[key] = val;
	}
}
