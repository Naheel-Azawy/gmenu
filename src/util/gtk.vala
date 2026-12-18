// Small GTK4 helpers and bindings that keep deprecated API out of the other files.

delegate void VoidFunc();

// GTK3's box.pack_start(w, expand, fill, padding) in GTK4 terms
void box_pack(Gtk.Box b, Gtk.Widget w, bool expand = false, int pad = 0) {
	if (b.orientation == Gtk.Orientation.HORIZONTAL) {
		w.hexpand = expand;
		if (pad > 0) {
			w.margin_start = pad;
			w.margin_end   = pad;
		}
	} else {
		w.vexpand = expand;
		if (pad > 0) {
			w.margin_top    = pad;
			w.margin_bottom = pad;
		}
	}
	b.append(w);
}

// Display-wide CSS. The functions are not deprecated, only the class
// they are declared in is, so they are bound here.
[CCode (cname = "gtk_style_context_add_provider_for_display", cheader_filename = "gtk/gtk.h")]
extern void css_add_provider(Gdk.Display display, Gtk.StyleProvider provider, uint priority);
[CCode (cname = "gtk_style_context_remove_provider_for_display", cheader_filename = "gtk/gtk.h")]
extern void css_remove_provider(Gdk.Display display, Gtk.StyleProvider provider);

// Texture from a pixbuf without the API deprecated in GTK 4.20.
Gdk.Texture texture_from_pixbuf(Gdk.Pixbuf pb) {
	var bytes = pb.read_pixel_bytes();
	return new Gdk.MemoryTexture(pb.width, pb.height,
		pb.has_alpha ? Gdk.MemoryFormat.R8G8B8A8 : Gdk.MemoryFormat.R8G8B8,
		bytes, pb.rowstride);
}

// X window id of a surface, without the binding deprecated in GTK 4.18.
[CCode (cname = "gdk_x11_surface_get_xid", cheader_filename = "gdk/x11/gdkx.h")]
extern ulong x11_surface_xid(Gdk.Surface surface);

// Ask for a dark scheme with whichever setting this GTK version has.
void prefer_dark() {
	var s = Gtk.Settings.get_default();
	var cls = (ObjectClass) s.get_type().class_ref();
	if (cls.find_property("gtk-interface-color-scheme") != null) {
		s.set("gtk-interface-color-scheme", 2);	// GTK_INTERFACE_COLOR_SCHEME_DARK
	} else {
		s.set("gtk-application-prefer-dark-theme", true);
	}
}
