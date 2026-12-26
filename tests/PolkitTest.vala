// The authentication dialog and agent against a fake polkit session, and "Ask for Permission" against a fake
// family service

[DBus (name = "com.oculusdesktop.Family1")]
public class FakeFamily : Object {
    public signal void requests_changed ();

    [DBus (visible = false)]
    public string state = "none";
    [DBus (visible = false)]
    public string? refusal = null;
    [DBus (visible = false)]
    public string asked = "";

    public string prepare_prompt (string cookie) throws Error {
        return state;
    }

    public void ask_permission (string cookie) throws Error {
        if (refusal != null) {
            throw new IOError.FAILED (refusal);
        }
        asked = cookie;
        state = "waiting";
    }
}

static FakeFamily family;
// The dialog only borrows its Cancellable, which in the agent lives as long as the request
static GenericArray<Cancellable> cancellables;
static TestDBus test_bus;

static List<Polkit.Identity> identities (bool several = false) {
    var list = new List<Polkit.Identity> ();
    list.append (new Polkit.UnixUser ((int) Posix.getuid ()));
    if (several) {
        list.append (new Polkit.UnixGroup (0));
    }
    return list;
}

static Ag.PolkitDialog dialog_for (List<Polkit.Identity> idents, Polkit.Details details, Cancellable cancellable) {
    cancellables.add (cancellable);
    var dialog = new Ag.PolkitDialog ("Install software", "", details, "cookie-1", idents, cancellable);
    dialog.present ();
    return dialog;
}

static Gtk.PasswordEntry entry (Gtk.Window dialog) {
    return (Gtk.PasswordEntry) all (dialog, typeof (Gtk.PasswordEntry))[0];
}

static void password_accepted () {
    var idents = identities ();
    var dialog = dialog_for (idents, new Polkit.Details (), new Cancellable ());
    int done = 0;
    dialog.done.connect (() => done++);
    var session = PolkitAgent.Session.latest;
    assert_cmpstr (session.cookie, EQ, "cookie-1");
    assert_cmpstr (session.identity.to_string (), EQ, idents.data.to_string ());

    session.request ("Password or PIN: ", false);
    assert_cmpstr (entry (dialog).placeholder_text, EQ, "Password or PIN");
    session.request ("Password: ", false);
    assert_true (entry (dialog).placeholder_text == null || entry (dialog).placeholder_text == "");
    session.show_info ("Touch the fingerprint reader");

    entry (dialog).text = "hunter2";
    button (dialog, "Authenticate").clicked ();
    assert_cmpstr (session.answer, EQ, "hunter2");
    assert_false (dialog.sensitive);

    session.completed (true);
    session.completed (true);
    assert_cmpint (done, EQ, 1);
    assert_false (dialog.was_canceled);
    dialog.destroy ();
}

static void password_refused () {
    var dialog = dialog_for (identities (), new Polkit.Details (), new Cancellable ());
    var first = PolkitAgent.Session.latest;
    entry (dialog).text = "wrong";
    button (dialog, "Authenticate").clicked ();
    first.completed (false);

    // A new attempt starts with an empty field, and the dialog says why after shaking
    assert_true (PolkitAgent.Session.latest != first);
    assert_cmpstr (entry (dialog).text, EQ, "");
    wait_for (() => label_containing (dialog, "Authentication failed") != null && dialog.sensitive);
    dialog.destroy ();
}

static void dismissed () {
    var dialog = dialog_for (identities (), new Polkit.Details (), new Cancellable ());
    int done = 0;
    dialog.done.connect (() => done++);
    var session = PolkitAgent.Session.latest;
    button (dialog, "Cancel").clicked ();
    assert_true (session.cancelled);
    assert_true (dialog.was_canceled);
    assert_cmpint (done, EQ, 1);
    dialog.destroy ();

    var cancellable = new Cancellable ();
    var closed_by_polkit = dialog_for (identities (), new Polkit.Details (), cancellable);
    cancellable.cancel ();
    assert_true (closed_by_polkit.was_canceled);
    closed_by_polkit.destroy ();
}

static void choosing_who () {
    var one = dialog_for (identities (), new Polkit.Details (), new Cancellable ());
    assert_false (((Gtk.ComboBox) all (one, typeof (Gtk.ComboBox))[0]).visible);
    one.destroy ();

    var two = dialog_for (identities (true), new Polkit.Details (), new Cancellable ());
    var combo = (Gtk.ComboBox) all (two, typeof (Gtk.ComboBox))[0];
    assert_true (combo.visible && combo.sensitive);
    var before = PolkitAgent.Session.started;
    combo.active = 1;
    assert_cmpint (PolkitAgent.Session.started, EQ, before + 1);
    assert_true (PolkitAgent.Session.latest.identity is Polkit.UnixGroup);
    combo.active = -1;
    // With nobody chosen, authenticating starts a session for the last one
    button (two, "Authenticate").clicked ();
    assert_cmpint (PolkitAgent.Session.started, EQ, before + 2);
    two.destroy ();
}

static void app_access () {
    var details = new Polkit.Details ();
    details.insert ("oculus.app-name", "Backup");
    details.insert ("oculus.grant-name", "Back up everything");
    details.insert ("oculus.grant-description", "Copies all files.");
    details.insert (
        "oculus.capabilities",
        "CAP_SYS_ADMIN\ta\nCAP_SETUID\tb\nCAP_DAC_OVERRIDE\tc\nCAP_DAC_READ_SEARCH\td\nCAP_CHOWN\te\n" +
        "CAP_FOWNER\tf\nCAP_NET_ADMIN\tg\nCAP_NET_BIND_SERVICE\th\nCAP_SYS_TIME\tSet the clock\nbroken"
    );
    details.insert ("oculus.keeps", "yes");
    var dialog = dialog_for (identities (), details, new Cancellable ());

    assert_nonnull (label_containing (dialog, "Backup asks for access."));
    assert_nonnull (label_containing (dialog, "The app says: Back up everything. Copies all files."));
    string[] lines = {
        "• Do anything an administrator can (CAP_SYS_ADMIN)",
        "• Act as any account, including the administrator (CAP_SETUID)",
        "• Change files in its folders, whoever they belong to (CAP_DAC_OVERRIDE)",
        "• Read files in its folders, whoever they belong to (CAP_DAC_READ_SEARCH)",
        "• Change who owns files in its folders (CAP_CHOWN)",
        "• Change the permissions of files in its folders (CAP_FOWNER)",
        "• Change how the computer connects to networks (CAP_NET_ADMIN)",
        "• Offer services on the network (CAP_NET_BIND_SERVICE)",
        // An unknown capability is described in the host's own words
        "• Set the clock (CAP_SYS_TIME)",
    };
    foreach (unowned var line in lines) {
        assert_nonnull (label_containing (dialog, line));
    }
    assert_null (label_containing (dialog, "broken"));
    assert_nonnull (label_containing (dialog, "keep this access"));
    dialog.destroy ();

    // Without the host's details the plain message is shown
    var plain = dialog_for (identities (), new Polkit.Details (), new Cancellable ());
    assert_nonnull (label_containing (plain, "Install software"));
    assert_null (label_containing (plain, "asks for access"));
    plain.destroy ();
}

static void asking_a_parent () {
    family.state = "ask";
    family.refusal = "No parent is reachable";
    var dialog = dialog_for (identities (), new Polkit.Details (), new Cancellable ());
    int done = 0;
    dialog.done.connect (() => done++);
    var session = PolkitAgent.Session.latest;

    wait_for (() => button (dialog, "Ask for Permission").is_visible ());
    var ask = button (dialog, "Ask for Permission");
    ask.clicked ();
    wait_for (() => label_containing (dialog, "No parent is reachable") != null);
    assert_true (ask.sensitive);

    family.refusal = null;
    ask.clicked ();
    wait_for (() => label_containing (dialog, "Waiting for a parent") != null);
    assert_cmpstr (family.asked, EQ, "cookie-1");
    assert_false (ask.visible);

    family.state = "declined";
    family.requests_changed ();
    wait_for (() => label_containing (dialog, "Your parent said no.") != null);

    family.state = "approved";
    family.requests_changed ();
    family.requests_changed ();
    wait_for (() => done == 1);
    assert_true (session.cancelled);
    assert_false (dialog.was_canceled);
    dialog.destroy ();
}

static void agent () {
    var agent = new Ag.Agent ();
    int result = -1;
    bool refused = false;

    agent.initiate_authentication.begin (
        "a", "m", "", new Polkit.Details (), "c", new List<Polkit.Identity> (), null, (obj, res) => {
            try {
                result = (int) agent.initiate_authentication.end (res);
            } catch (Error e) {
                error (e.message);
            }
        }
    );
    wait_for (() => result == 0);

    var idents = identities ();
    agent.initiate_authentication.begin (
        "a", "m", "", new Polkit.Details (), "c", idents, new Cancellable (), (obj, res) => {
            try {
                result = (int) agent.initiate_authentication.end (res);
            } catch (Error e) {
                error (e.message);
            }
        }
    );
    PolkitAgent.Session.latest.completed (true);
    wait_for (() => result == 1);

    // Dismissing the dialog is reported to polkit as a cancellation, not as a finished attempt
    agent.initiate_authentication.begin (
        "a", "m", "", new Polkit.Details (), "c", idents, new Cancellable (), (obj, res) => {
            try {
                agent.initiate_authentication.end (res);
            } catch (Error e) {
                refused = e is Polkit.Error.CANCELLED;
            }
        }
    );
    button (toplevel (typeof (Ag.PolkitDialog)), "Cancel").clicked ();
    wait_for (() => refused);
}

static void portal_dialog () {
    var dialog = new Ag.PortalDialog () {
        allow_label = "Erase",
        cancel_label = "Keep",
        action_type = DESTRUCTIVE,
        form_valid = false
    };
    dialog.present ();
    var erase = button (dialog, "Erase");
    var keep = button (dialog, "Keep");
    assert_false (erase.sensitive);
    assert_true (erase.has_css_class (Granite.CssClass.DESTRUCTIVE));
    assert_true (dialog.default_widget == keep);
    dialog.action_type = SUGGESTED;
    assert_true (dialog.default_widget == erase);

    var responses = new GenericArray<string> ();
    dialog.response.connect ((response) => responses.add (response.to_id ().to_string ()));
    dialog.form_valid = true;
    erase.clicked ();
    keep.clicked ();
    dialog.close ();
    assert_cmpstr (string.joinv (",", responses.data), EQ, "0,1,2");
}

// Each case gets a family service of its own on a connection of its own, and no polkit session from earlier ones
private class Fixture {
    private unowned TestFunc body;
    private DBusConnection? connection = null;

    public Fixture (TestFunc body) {
        this.body = body;
    }

    public void set_up () {
        family = new FakeFamily ();
        cancellables = new GenericArray<Cancellable> ();
        PolkitAgent.Session.latest = null;
        PolkitAgent.Session.started = 0;
        try {
            connection = new DBusConnection.for_address_sync (test_bus.get_bus_address (),
                DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION);
            connection.register_object ("/com/oculusdesktop/Family1", family);
            connection.call_sync (
                "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName",
                new Variant ("(su)", "com.oculusdesktop.Family1", 0), null, DBusCallFlags.NONE, -1
            );
        } catch (Error e) {
            error (e.message);
        }
    }

    public void run () {
        body ();
    }

    public void tear_down () {
        if (connection == null) {
            return;
        }
        destroy_windows ();
        cancellables = null;
        try {
            // Gives up the name with it
            connection.close_sync ();
        } catch (Error e) {
            error (e.message);
        }
        connection = null;
        family = null;
    }
}

static GenericArray<Fixture> fixtures;

static void add (TestSuite suite, string name, TestFunc body) {
    var fixture = new Fixture (body);
    fixtures.add (fixture);
    suite.add (new TestCase (name, fixture.set_up, (TestFixtureFunc) fixture.run, fixture.tear_down));
}

public static int main (string[] args) {
    // FamilyAsk looks for the family service on the system bus, which here is the test's own too
    var bus = start_private_bus ();
    if (bus == null) {
        return 77;
    }
    test_bus = bus;
    if (!Gtk.init_check ()) {
        test_bus.stop ();
        return 77;
    }
    run_tests (ref args);

    fixtures = new GenericArray<Fixture> ();
    var dialog = new TestSuite ("dialog");
    add (dialog, "accepted", password_accepted);
    add (dialog, "refused", password_refused);
    add (dialog, "dismissed", dismissed);
    add (dialog, "identities", choosing_who);
    add (dialog, "app-access", app_access);
    add (dialog, "ask-a-parent", asking_a_parent);
    TestSuite.get_root ().add_suite ((owned) dialog);
    var other = new TestSuite ("agent");
    add (other, "requests", agent);
    add (other, "portal-dialog", portal_dialog);
    TestSuite.get_root ().add_suite ((owned) other);

    var status = Test.run ();
    test_bus.stop ();
    return status;
}
