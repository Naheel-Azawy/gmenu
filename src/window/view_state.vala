using Gtk;

// Per-view settings in --server mode. A view is one screen of a driving
// script: it starts with `:: cmd=begin', is described by `:: cmd=set'
// and `:: cmd=bind' lines and the items, and is shown by `:: cmd=commit'.
// All of it reaches the main thread through the window's ordered op queue,
// so a new ViewState replaces the old one at exactly the right point
// between two views' items.
// one binding of a key: the action, and the condition for it (see when_holds())
class BindEntry {
	public string when;
	public string action;
	public BindEntry(string when, string action) {
		this.when = when;
		this.action = action;
	}
}

class ViewState {
	public int    id             = 0;
	public string kind           = "items"; // "items" or "text"
	public string prompt         = "";
	public string header         = "";
	public string query          = "";
	public string preview        = "";      // shell command; {} = item value, {n} = item index
	public string preview_pos    = "right"; // right, down or hidden
	public bool   multi          = false;   // marks (shift-up/down, ctrl-a...) allowed
	public string base_dir       = "";      // what item values are relative to
	public bool   fileicons      = false;   // icons from the file type of each item
	public int    index          = -1;      // initial cursor position
	public string layout         = "";      // "" = the user's own choice, else forced
	public string focus          = "";      // value of the item the cursor starts on (wins over index)
	public string delim          = "";      // non-empty: each line is fields, split on this
	public int    display_field  = 1;       // which field names the item (1-based)
	public int    value_field    = 1;       // which field an event reports
	public string columns        = "";      // detail view: "Title:field[:type[:width]];..."
	public string group_field    = "";      // sorted first, whatever the column sort: "N"
	public string sort           = "";      // initial sort: "COLUMN" or "COLUMN:desc" (1-based)
	public bool   thumbs         = false;   // images show themselves as their icon
	public string path           = "";      // path bar: "/a/b/c"
	public bool   dnd            = false;   // rows drag files, folders take drops (see dnd.vala)
	public string sort_default   = "";      // the sort until the user chooses one ("COLUMN[:desc]")
	public bool   path_card      = false;   // clicking the path bar asks the client for a card (event path-card)
	public string path_home      = "";      // the part of a path shown as the home icon
	public string status         = "";      // status bar, left; %n %t %m %c, %?m{..}
	public string status_right   = "";      // status bar, right
	public string empty          = "";      // shown when the view has no items
	public string empty_filtered = "";      // ... when the query matches none (default: a generic text)
	public string empty_icon     = "";
	public bool   layout_button  = true;    // the toolbar button that cycles the layout
	public bool   chrome_hidden  = false;   // no action bar, sidebar or status bar in this view
	public string side_active    = "";      // the sidebar entry that is highlighted
	public bool   keep_items     = false;   // begun with keep=items: nothing to clear or fill
	// key bindings: the default set, and named ones a client switches between
	public Gee.HashMap<string, Gee.ArrayList<BindEntry>> binds =
		new Gee.HashMap<string, Gee.ArrayList<BindEntry>>();
	public Gee.HashMap<string, Gee.HashMap<string, Gee.ArrayList<BindEntry>>> sets =
		new Gee.HashMap<string, Gee.HashMap<string, Gee.ArrayList<BindEntry>>>();
	public string bindset    = "";      // the active named set; its keys win over the default set
}
