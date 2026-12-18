// The yes/no confirmation mode.
delegate void OnYesNoAns(bool yes);

// `onans' must be `owned': it is captured by the win.onlaunch closure below,
// which outlives this call (and the caller's frame). A plain (unowned)
// delegate parameter keeps no reference to the closure data of the lambda
// passed in, so once the caller returned, `onans' pointed at freed memory
// and invoking it on a Yes/No click segfaulted.
int run_yesno(GMenuWin win, string? q=null, owned OnYesNoAns? onans=null) {
	if (win.opts.prompt == null) {
		win.opts.prompt = q == null ? "Are you sure?" : q + "?";
	}
	win.opts.dims     = "max(20%,360)*max(1%,110)";
	win.opts.index    = 0;
	win.opts.isize    = 0;
	win.opts.maxcols  = 2;
	win.opts.horiz    = true;
	win.opts.nosearch = true;
	win.opts.css      = "flowboxchild:selected {" +
		"background-color: rgba(255, 0, 0, 0.7);" +
		"color: black;" +
		"}";

	win.build();
	win.onlaunch = item => {
		bool yes = item.name == "Yes";
		if (onans != null) {
			onans(yes);
		} else {
			Process.exit(yes ? 0 : 1);
		}
		return true;
	};

	win.feed.push(new Item("Yes"));
	win.feed.push(new Item("No"));

	return 0;
}
