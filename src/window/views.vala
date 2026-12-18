// Applying a view's settings and finishing a view.
class Views {
	private GMenuWin win;

	public Views(GMenuWin win) {
		this.win = win;
	}

	internal void view_set(string key, string value) {
		this.win.queue.run_ui(() => {
			switch (key) {
			case "prompt":      this.win.vs.prompt      = value; break;
			// a command line cannot hold a newline: a client writes "\n"
			case "header":      this.win.vs.header      = value.replace("\\n", "\n"); break;
			case "query":       this.win.vs.query       = value; break;
			case "preview":     this.win.vs.preview     = value; break;
			case "preview-pos": this.win.vs.preview_pos = value; break;
			case "base":        this.win.vs.base_dir    = value; break;
			case "fileicons":   this.win.vs.fileicons   = (value == "true"); break;
			case "multi":       this.win.vs.multi       = (value == "true"); break;
			case "index":       this.win.vs.index       = int.parse(value); break;
			case "focus":       this.win.vs.focus       = value; break;
			case "delim":       this.win.vs.delim       = value == "tab" ? "\t" : value; break;
			case "columns":     this.win.vs.columns     = value; break;
			case "display-field": this.win.vs.display_field = int.parse(value); break;
			case "value-field": this.win.vs.value_field = int.parse(value); break;
			case "group-field": this.win.vs.group_field = value; break;
			case "sort":        this.win.vs.sort        = value; break;
			case "sort-default": this.win.vs.sort_default = value; break;
			case "thumbs":      this.win.vs.thumbs      = (value == "true"); break;
			case "dnd":         this.win.vs.dnd         = (value == "files" || value == "true"); break;
			case "path":        this.win.vs.path        = value; break;
			case "path-home":   this.win.vs.path_home   = value; break;
			case "path-card":   this.win.vs.path_card   = (value == "true"); break;
			case "status":      this.win.vs.status      = value; break;
			case "status-right": this.win.vs.status_right = value; break;
			case "side-active": this.win.vs.side_active = value; break;
			case "empty":       this.win.vs.empty = value; break;
			case "empty-filtered": this.win.vs.empty_filtered = value; break;
			case "empty-icon":  this.win.vs.empty_icon = value; break;
			case "layout-button": this.win.vs.layout_button = (value != "false"); break;
			case "chrome":      this.win.vs.chrome_hidden = (value == "hidden"); break;
			default: break;
			}
			if (this.win.vs.kind == "items" && !this.win.awaiting) {
				this.apply_view_chrome(); // a live change after commit
			}
			return false;
		});
	}

	internal void view_commit() {
		this.win.queue.run_ui(() => {
			this.finish_view();
			return false;
		});
	}

	// A text view that shows a file as another process appends to it
	internal void text_follow(string path, int64 offset) {
		this.win.queue.run_ui(() => {
			if (this.win.text_pane == null) return false;
			if (this.win.follow != null) this.win.follow.stop();
			this.win.follow = new TextFollow(this.win.text_pane, path, offset);
			return false;
		});
	}

	internal void text_append(string line) {
		this.win.queue.run_ui(() => {
			if (this.win.text_pane != null) this.win.text_pane.add_text(line);
			return false;
		});
	}

	internal void apply_view_chrome() {
		this.win.prompt_label.set_text(this.win.vs.prompt);
		this.win.prompt_label.set_visible(this.win.vs.prompt != "");
		this.win.header_label.set_markup(ansi_to_pango(this.win.vs.header));
		this.win.header_label.set_visible(this.win.vs.header != "");

		this.win.panes.update_panes();
		this.win.layout.layout_btn.set_visible(this.win.vs.layout == "" && this.win.vs.layout_button);

		this.win.abar.path.home = this.win.vs.path_home;
		this.win.abar.path.visible = this.win.vs.path != "" && !this.win.vs.chrome_hidden;
		this.win.abar.path.set_path(this.win.vs.path);
		this.win.abar.set_chrome_off(this.win.vs.chrome_hidden);
		this.win.abar.refresh_visible();
		this.win.sidebar.set_active(this.win.vs.side_active);
		this.win.panes.update_panes();
		this.win.status.update_status();
	}

	// The view is complete: show it, put the cursor where asked, and start
	// listening for the user again
	internal void finish_view() {
		trace("view-ready %d items".printf(this.win.items.length));
		if (this.win.busy_timer != 0) {
			GLib.Source.remove(this.win.busy_timer);
			this.win.busy_timer = 0;
		}
		this.win.stack.set_opacity(1.0);

		if (this.win.vs.kind == "text") {
			this.win.awaiting = false;
			this.win.text_pane.tv.grab_focus();
			return;
		}

		this.apply_view_chrome();

		this.win.suppress_search = true;
		this.win.search_entry.text = this.win.vs.query;
		this.win.suppress_search = false;
		this.win.srv.details.set_view_options(this.win.vs);
		this.win.layout.apply_layout();
		if (this.win.vs.keep_items) {
			this.win.srv.update();
		} else {
			this.win.srv.end_fill();
		}

		// the cursor goes where the view asked (a value, else an index),
		// else it stays, else the first item
		bool placed = false;
		if (this.win.vs.focus != "") {
			for (int i = 0; i < this.win.items.length; i++) {
				if (this.win.items[i].get_value() == this.win.vs.focus) {
					placed = this.win.srv.cursor_to_index(i, false);
					break;
				}
			}
		}
		if (!placed && this.win.vs.index >= 0) placed = this.win.srv.cursor_to_index(this.win.vs.index, false);
		if (!placed && this.win.vs.keep_items && this.win.srv.cursor_item() != null) placed = true;
		if (!placed) this.win.srv.cursor_first();
		if (this.win.pending_marks.size > 0) this.win.srv.mark_values(this.win.pending_marks);
		// the model is laid out over a few frames: keep scrolling to the
		// cursor until it has settled
		int tries = 0;
		var cur = this.win.srv.cursor_item();
		GLib.Timeout.add(40, () => {
			if (this.win.awaiting || this.win.srv.cursor_item() != cur) return false;
			this.win.srv.scroll_to_cursor();
			tries++;
			return tries < 10;
		});

		this.win.awaiting = false;
		trace("view-ready");
		this.win.search.focus_content();
		this.win.events.schedule_preview();
	}
}
