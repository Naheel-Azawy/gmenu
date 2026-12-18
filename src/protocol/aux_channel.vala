// --aux FIFO: a second input of a --server session, for helper processes of
// the driver (background jobs) that must report while the driver is busy or
// waiting. It takes only commands that cannot disturb a view being sent on
// stdin:
//   :: cmd=progress id=J label=".." text=".." value=0..1 [cancel=true]
//      (value=-1: no known end)
//   :: cmd=progress-end id=J
//   :: cmd=toast text=".." [id=.. action=..]     :: cmd=toast-clear
//   :: cmd=inject key=NAME   an event, as if a key had been pressed; its
//      values are the item under the cursor, then the marked items
// One command per line, each written with a single write (a line shorter than
// 4096 bytes is not mixed with another process's).

void aux_dispatch(GMenuWin win, string line) {
	int split = frag_find_split(line);
	if (split < 0) return;
	var f = frag_parse(line[split + 2:]);
	if (f == null || !f.has_key("cmd")) return;
	foreach (var key in f.keys) {
		if (!frag_key_known(key)) return;
	}
	switch (f["cmd"]) {
	case "progress":
		if (!f.has_key("id")) return;
		win.events.job_update(f["id"], f.has_key("label") ? f["label"] : "",
					   f.has_key("text") ? f["text"] : "",
					   f.has_key("value") ? double.parse(f["value"]) : -1.0,
					   f.has_key("cancel") && f["cancel"] == "true");
		break;
	case "progress-end":
		if (f.has_key("id")) win.events.job_end(f["id"]);
		break;
	case "toast":
	case "toast-clear":
	case "inject":
		frag_dispatch_cmd(win, f);
		break;
	default:
		break;
	}
}

void aux_start(GMenuWin win, string path) {
	new Thread<int>("aux", () => {
		// read-write: opening the read end of a fifo must not wait for a
		// writer, and the end of one writer is not the end of the input
		var fs = FileStream.open(path, "r+");
		if (fs == null) return 1;
		string? line = null;
		while ((line = fs.read_line()) != null) {
			if (line != "") aux_dispatch(win, line);
		}
		return 0;
	});
}
