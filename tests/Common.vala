delegate bool Condition ();

static void wait_for (Condition condition) {
    var deadline = get_monotonic_time () + 10 * TimeSpan.SECOND;
    while (!condition ()) {
        assert_true (get_monotonic_time () < deadline);
        if (!MainContext.default ().iteration (false)) {
            Thread.usleep (1000);
        }
    }
}

static void collect (Gtk.Widget root, Type type, GenericArray<Gtk.Widget> found) {
    if (root.get_type ().is_a (type)) {
        found.add (root);
    }

    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        collect (child, type, found);
    }
}

static GenericArray<Gtk.Widget> all (Gtk.Widget root, Type type) {
    var found = new GenericArray<Gtk.Widget> ();
    collect (root, type, found);
    return found;
}

static Gtk.Button? button (Gtk.Widget root, string label) {
    var buttons = all (root, typeof (Gtk.Button));
    foreach (unowned var widget in buttons.data) {
        if (((Gtk.Button) widget).label == label) {
            return (Gtk.Button) widget;
        }
    }
    return null;
}

static Gtk.Label? label_containing (Gtk.Widget root, string text) {
    var labels = all (root, typeof (Gtk.Label));
    foreach (unowned var widget in labels.data) {
        if (text in ((Gtk.Label) widget).label) {
            return (Gtk.Label) widget;
        }
    }
    return null;
}

static Gtk.Widget? toplevel (Type type) {
    var toplevels = Gtk.Window.get_toplevels ();
    for (uint i = 0; i < toplevels.get_n_items (); i++) {
        var window = (Gtk.Window) toplevels.get_item (i);
        if (window.get_type () == type && window.visible) {
            return window;
        }
    }
    return null;
}

// Granite asks the desktop portal whether dark style is preferred. A stand-in answers "no preference".
static DBusMessage? answer_portal (DBusConnection connection, owned DBusMessage message, bool incoming) {
    if (!incoming || message.get_message_type () != DBusMessageType.METHOD_CALL
        || message.get_interface () != "org.freedesktop.portal.Settings") {
        return message;
    }

    var no_preference = new Variant.uint32 (0);
    var reply = new DBusMessage.method_reply (message);
    if (message.get_member () == "ReadAll") {
        reply.set_body (new Variant.parsed ("(@a{sa{sv}} {},)"));
    } else if (message.get_body ().get_child_value (1).get_string () != "color-scheme") {
        reply = new DBusMessage.method_error_literal (message, "org.freedesktop.portal.Error.NotFound",
                                                      "no such setting");
    } else if (message.get_member () == "Read") {
        reply.set_body (new Variant.tuple ({ new Variant.variant (new Variant.variant (no_preference)) }));
    } else {
        reply.set_body (new Variant.tuple ({ new Variant.variant (no_preference) }));
    }
    try {
        connection.send_message (reply, DBusSendMessageFlags.NONE, null);
    } catch (Error e) {
        warning ("%s", e.message);
    }
    return null;
}

static DBusConnection portal;

static void start_portal (string address) {
    try {
        portal = new DBusConnection.for_address_sync (address,
            DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION);
        portal.add_filter (answer_portal);
        portal.call_sync ("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName",
                          new Variant ("(su)", "org.freedesktop.portal.Desktop", 0), null, DBusCallFlags.NONE, -1);
    } catch (Error e) {
        error (e.message);
    }
}

// A session bus of the test's own, which also stands for the system bus. Null where there is no dbus-daemon.
// Starting one forgets the display, so call this before GTK starts.
static TestDBus? start_private_bus () {
    if (Environment.find_program_in_path ("dbus-daemon") == null) {
        return null;
    }
    var display = Environment.get_variable ("DISPLAY");
    var wayland = Environment.get_variable ("WAYLAND_DISPLAY");
    var runtime = Environment.get_variable ("XDG_RUNTIME_DIR");
    var bus = new TestDBus (TestDBusFlags.NONE);
    bus.up ();
    if (display != null) {
        Environment.set_variable ("DISPLAY", display, true);
    }
    if (wayland != null) {
        Environment.set_variable ("WAYLAND_DISPLAY", wayland, true);
    }
    if (runtime != null) {
        Environment.set_variable ("XDG_RUNTIME_DIR", runtime, true);
    }
    Environment.set_variable ("DBUS_SYSTEM_BUS_ADDRESS", bus.get_bus_address (), true);
    start_portal (bus.get_bus_address ());
    return bus;
}

// Whatever a case left open goes with it
static void destroy_windows () {
    var toplevels = Gtk.Window.get_toplevels ();
    var open = new GenericArray<Gtk.Window> ();
    for (uint i = 0; i < toplevels.get_n_items (); i++) {
        open.add ((Gtk.Window) toplevels.get_item (i));
    }
    foreach (unowned var window in open.data) {
        window.destroy ();
    }
}

static int run_tests (ref unowned string[] args) {
    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);
    Granite.init ();
    return 0;
}
