// Keyring prompts, asked for over the bus the way gnome-keyring does it

static Gcr.SystemPrompt open_prompt () {
    Gcr.SystemPrompt? prompt = null;
    Gcr.SystemPrompt.open_async.begin (5, null, (obj, res) => {
        try {
            prompt = Gcr.SystemPrompt.open_async.end (res);
        } catch (Error e) {
            error (e.message);
        }
    });
    wait_for (() => prompt != null);
    prompt.title = "Unlock";
    prompt.message = "Unlock your keyring";
    prompt.description = "An app wants a password";
    prompt.continue_label = "Unlock";
    prompt.cancel_label = "Deny";
    return prompt;
}

// Presses a button of the dialog of this kind once it is on screen
static void answer (Type type, string label, string? password, bool? remember) {
    Timeout.add (50, () => {
        var dialog = toplevel (type);
        if (dialog == null) {
            return Source.CONTINUE;
        }
        if (password != null) {
            ((Gtk.PasswordEntry) all (dialog, typeof (Gtk.PasswordEntry))[0]).text = password;
        }
        if (remember != null) {
            ((Gtk.CheckButton) all (dialog, typeof (Gtk.CheckButton))[0]).active = remember;
        }
        button (dialog, label).clicked ();
        return Source.REMOVE;
    });
}

static string? ask_password (Gcr.SystemPrompt prompt) {
    var done = false;
    string? password = null;
    prompt.password_async.begin (null, (obj, res) => {
        try {
            password = prompt.password_async.end (res);
        } catch (Error e) {
            error (e.message);
        }
        done = true;
    });
    wait_for (() => done);
    return password;
}

static Gcr.PromptReply ask_confirmation (Gcr.SystemPrompt prompt) {
    var done = false;
    var reply = Gcr.PromptReply.CANCEL;
    prompt.confirm_async.begin (null, (obj, res) => {
        try {
            reply = prompt.confirm_async.end (res);
        } catch (Error e) {
            error (e.message);
        }
        done = true;
    });
    wait_for (() => done);
    return reply;
}

// Closing has to be asynchronous: the prompter answers on this same main loop
static void finish (Gcr.SystemPrompt prompt) {
    var done = false;
    prompt.close_async.begin (null, (obj, res) => {
        try {
            prompt.close_async.end (res);
        } catch (Error e) {
            error (e.message);
        }
        done = true;
    });
    wait_for (() => done);
    wait_for (() => toplevel (typeof (Ag.GcrPasswordDialog)) == null && toplevel (typeof (Ag.GcrConfirmDialog)) == null);
}

static void password () {
    var prompt = open_prompt ();
    prompt.choice_label = "Unlock automatically";
    answer (typeof (Ag.GcrPasswordDialog), "Unlock", "sesame", null);
    assert_cmpstr (ask_password (prompt), EQ, "sesame");
    // Remembering is ticked from the start, so the passphrase is saved the first time
    assert_true (prompt.choice_chosen);
    finish (prompt);
}

static void password_denied () {
    var prompt = open_prompt ();
    prompt.choice_label = "Unlock automatically";
    prompt.warning = "Wrong password";
    answer (typeof (Ag.GcrPasswordDialog), "Deny", "sesame", true);
    // A null password is how the app learns that the person cancelled; what was typed must not reach it
    assert_null (ask_password (prompt));
    assert_false (prompt.choice_chosen);
    finish (prompt);
}

// gnome-keyring asks again on the same prompt after a wrong password
static void password_again () {
    var prompt = open_prompt ();
    answer (typeof (Ag.GcrPasswordDialog), "Unlock", "wrong", null);
    assert_cmpstr (ask_password (prompt), EQ, "wrong");
    answer (typeof (Ag.GcrPasswordDialog), "Unlock", "sesame", null);
    assert_cmpstr (ask_password (prompt), EQ, "sesame");
    finish (prompt);
}

static void confirmation () {
    var prompt = open_prompt ();
    answer (typeof (Ag.GcrConfirmDialog), "Unlock", null, null);
    assert_true (ask_confirmation (prompt) == Gcr.PromptReply.CONTINUE);
    finish (prompt);

    var denied = open_prompt ();
    answer (typeof (Ag.GcrConfirmDialog), "Deny", null, null);
    assert_true (ask_confirmation (denied) == Gcr.PromptReply.CANCEL);
    finish (denied);
}

public static int main (string[] args) {
    if (Environment.get_variable ("DBUS_SESSION_BUS_ADDRESS") == null || !Gtk.init_check ()) {
        return 77;
    }
    run_tests (ref args);

    var agent = new Ag.GcrAgent ();
    Test.add_func ("/keyring/password", password);
    Test.add_func ("/keyring/password-denied", password_denied);
    Test.add_func ("/keyring/password-again", password_again);
    Test.add_func ("/keyring/confirmation", confirmation);
    var result = Test.run ();
    agent.unregister (false);
    return result;
}
