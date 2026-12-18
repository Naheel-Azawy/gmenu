using Gee;
using Posix;

const string NAME = "gmenu";

const string[] terminals = {
	"gtrm",
	"st",
	"foot",
	"kitty",
	"gnome-terminal",
	"xterm"
};

const string[] editors = {
	"micro",
	"nano",
	"emacs",
	"nvim",
	"vim",
	"vi"
};

string[]                 which_paths = null;
HashMap<string, string?> which_cache = null;

string? which(string cmd) {
	if (which_paths == null) {
		var env_path = Environment.get_variable("PATH");
		if (env_path != null) {
			which_paths = env_path.split(":");
			which_cache = new HashMap<string, string?>();
		}
	}
	if (which_cache != null && which_cache.has_key(cmd)) {
		return which_cache[cmd];
	}
	string? ret = null;
	if (which_paths != null) {
		File f;
		foreach (var p in which_paths) {
			f = File.new_for_path(@"$p/$cmd");
			if (f.query_exists()) {
				ret = f.get_path();
				break;
			}
		}
	}
	if (which_cache != null) {
		which_cache[cmd] = ret;
	}
	return ret;
}

bool exists(string cmd) {
	return which(cmd) != null;
}

string clean_path(string path) {
	if (path.has_prefix("~")) {
		return Environment.get_home_dir() + path[1:];
	}
	return path;
}

// Single-quotes `s' for safe embedding in a shell command line: wraps it in
// '...' and escapes any single quotes it contains as '\'' (close the
// quote, an escaped literal quote, reopen the quote), so content coming
// from a file path, a package name, or the like can't break out of the
// quoting it's embedded in.
string shell_quote(string s) {
	return "'" + s.replace("'", "'\\''") + "'";
}

// GL costs a list of lines some 70 MB: GDK opens Mesa (with many drivers
// also LLVM) at start, even when the window is then drawn by cairo. So GL is
// off unless the user picks a renderer with GSK_RENDERER (ngl, gl, vulkan).
// GTK before 4.16 reads GDK_DEBUG=gl-disable, later ones GDK_DISABLE=gl.
string? gl_var = null;  // the variable changed, and its value before
string? gl_old = null;

void no_gl_unless_asked() {
	if (Environment.get_variable("GSK_RENDERER") != null) return;
	bool old_gtk = Gtk.get_major_version() == 4 && Gtk.get_minor_version() < 16;
	gl_var = old_gtk ? "GDK_DEBUG" : "GDK_DISABLE";
	string val = old_gtk ? "gl-disable" : "gl";
	gl_old = Environment.get_variable(gl_var);
	Environment.set_variable(gl_var, gl_old == null || gl_old == "" ? val : gl_old + "," + val, true);
	// and go straight to cairo, without trying GL and Vulkan first
	Environment.set_variable("GSK_RENDERER", "cairo", true);
}

// The environment of the programs gmenu starts: as gmenu got it
string[] child_env() {
	string[] env = Environ.get();
	if (gl_var != null) {
		env = Environ.unset_variable(env, "GSK_RENDERER");
		env = gl_old == null ? Environ.unset_variable(env, gl_var)
		                     : Environ.set_variable(env, gl_var, gl_old, true);
	}
	return env;
}

int system(string cmd) {
	try {
		string[] argv;
		Shell.parse_argv(cmd, out argv);
		Process.spawn_async(null, argv, child_env(), SpawnFlags.SEARCH_PATH, null, null);
		return 0;
	} catch (Error e) {
		return -1;
	}
}

string? uninstall_cmd_of(string file, string query_cmd, string uninstall_cmd) {
	// query_cmd/uninstall_cmd come from Opts (GMENU_PKG_QUERY_CMD /
	// GMENU_PKG_UNINSTALL_CMD, defaulting to pacman); the output parsing
	// below still assumes pacman's own "is owned by" wording -- see the
	// comment on those fields in opts.vala
	string[] query_argv = query_cmd.split(" ");
	if (query_argv.length == 0 || !exists(query_argv[0])) return null;

	string o;
	string e;
	int status;
	try {
		Process.spawn_command_line_sync(query_cmd + " " + shell_quote(Posix.realpath(file)),
										out o,
										out e,
										out status);
	} catch (SpawnError e) {
		return null;
	}

	if (status != 0) return null;
	string[] s;
	s = o.split(" is owned by ");
	if (s.length != 2) return null;
	s = s[1].split(" ");
	if (s.length != 2) return null;
	string owner = s[0];

	return uninstall_cmd + " " + owner;
}

string? get_terminal() {
	string trm = Environment.get_variable("TERMINAL");
	if (trm != null) return trm;

	foreach (var t in terminals) {
		trm = which(t);
		if (trm != null) {
			return trm;
		}
	}

	GLib.stderr.printf("Set $TERMINAL or install one of %s\n",
					   string.joinv(", ", (string[]) terminals));
	return null;
}

int run_on_terminal(string cmd) {
	var trm = get_terminal();
	if (trm == null) {
		return -1;
	}
	return system(trm + " -e " + cmd);
}

string? get_editor(string? preferred = null) {
	// `preferred' is Opts.editor (GMENU_EDITOR); it outranks $EDITOR and
	// autodetection, same relative priority $EDITOR already had over the
	// autodetected `editors' list
	if (preferred != null) return preferred;

	string editor = Environment.get_variable("EDITOR");
	if (editor != null) return editor;

	foreach (var e in editors) {
		editor = which(e);
		if (editor != null) {
			return editor;
		}
	}

	GLib.stderr.printf("Set $EDITOR or install one of %s\n",
					   string.joinv(", ", (string[]) terminals));
	return null;
}

int edit(string f, string? preferred_editor = null) {
	var editor = get_editor(preferred_editor);
	if (editor == null) {
		return -1;
	}
	return run_on_terminal(editor + " " + shell_quote(f));
}

int locate_file(string f) {
	if (!exists("xdg-open")) return -1;
	string dir = GLib.Path.get_dirname(f);
	return system("xdg-open " + shell_quote(dir));
}

// ---- memory ----
[CCode (cname = "mallopt", cheader_filename = "malloc.h")]
extern int mallopt(int param, int value);
[CCode (cname = "malloc_trim", cheader_filename = "malloc.h")]
extern int malloc_trim(size_t pad);

// glibc gives every thread that allocates its own 64 MB arena: with GTK's
// threads and the icon decoders that is most of the virtual size. Two are
// plenty here.
void memory_setup() {
	mallopt(-8 /* M_ARENA_MAX */, 2);
}

// After a burst of work (decoding images at full size to make thumbnails),
// glibc keeps the freed memory. Give it back once things are quiet.
uint memory_trim_id = 0;
void memory_trim_soon() {
	if (memory_trim_id != 0) return;
	memory_trim_id = GLib.Timeout.add(1500, () => {
		memory_trim_id = 0;
		malloc_trim(0);
		return false;
	});
}
