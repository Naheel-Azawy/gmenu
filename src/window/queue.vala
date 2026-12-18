// Requests for the main thread: the stdin thread queues them, one idle callback runs them in short slices.
// one queued request
class UiOp {
	public SourceFunc fn;
	public UiOp(owned SourceFunc f) {
		this.fn = (owned) f;
	}
}

class UiQueue {
	private GMenuWin win;

	public UiQueue(GMenuWin win) {
		this.win = win;
	}

	// Everything that touches the widgets (adding, replacing and deleting
	// items, building the window, applying a live option...) is requested
	// from the stdin-reading thread, but must run on the main thread.
	// Each request used to become its own Idle source, and push() then
	// spun a nested main loop after every item to keep the window alive
	// -- slow, and recursive, since each nested loop dispatched the next
	// pending push, which spun its own. Requests now go into one queue
	// (run_ui()), in order, which one idle callback (drain_ops()) works
	// through in short, time-boxed slices, yielding to redraws and input
	// in between. The slice length is the only thing the responsiveness of
	// the window during a large load depends on.
	internal const int64 SLICE_US = 8000;

	internal Mutex          ops_mx        = Mutex();

	internal GLib.Queue<UiOp> ops           = new GLib.Queue<UiOp>();
	internal bool             drain_pending = false;

	internal bool loading_dirty        = false;
	internal bool index_scroll_pending = false;

	// Runs `fn' on the main thread, in order with everything else passed
	// to run_ui() -- immediately, inline, with --sync (no main loop is
	// running yet then, and everything is already in order).
	internal void run_ui(owned SourceFunc fn) {
		if (this.win.opts.sync) {
			fn();
			return;
		}
		bool kick = false;
		this.ops_mx.lock();
		this.ops.push_tail(new UiOp((owned) fn));
		if (!this.drain_pending) {
			this.drain_pending = true;
			kick = true;
		}
		this.ops_mx.unlock();
		if (kick) {
			GLib.Idle.add(this.drain_ops);
		}
	}

	internal bool drain_ops() {
		int64 deadline = GLib.get_monotonic_time() + SLICE_US;
		while (!main_ended) {
			UiOp? op;
			this.ops_mx.lock();
			op = this.ops.pop_head();
			if (op == null) {
				this.drain_pending = false;
			}
			this.ops_mx.unlock();

			if (op == null) {
				this.drain_done();
				return false;
			}
			op.fn();
			if (GLib.get_monotonic_time() >= deadline) {
				this.drain_done();
				return true; // more may be queued; come back after redraws
			}
		}
		return false;
	}

	// Once per slice, instead of once per item
	internal void drain_done() {
		if (this.loading_dirty) {
			this.loading_dirty = false;
			this.win.feed.loading_update();
		}

		// scroll into initially selected item, if any. Deferred a little:
		// the item only has an allocation once GTK has laid it out.
		if (this.win.opts.index >= 0 &&
			this.win.items.length > this.win.opts.index &&
			!this.index_scroll_pending) {
			this.index_scroll_pending = true;
			GLib.Timeout.add(40, () => {
				this.index_scroll_pending = false;
				this.win.srv.scroll_to_cursor();
				return false;
			});
		}
	}
}
