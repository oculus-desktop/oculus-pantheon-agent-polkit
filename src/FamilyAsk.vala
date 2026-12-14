/*
 * SPDX-License-Identifier: LGPL-2.1-or-later
 * SPDX-FileCopyrightText: 2026 Oculus Desktop
 */

[DBus (name = "com.oculusdesktop.Family1")]
private interface Ag.Family : Object {
    public signal void requests_changed ();
    public abstract async string prepare_prompt (string cookie) throws GLib.Error;
    public abstract async void ask_permission (string cookie) throws GLib.Error;
}

/* "Ask for Permission": for an account a parent supervises, the parent can answer this prompt from their own
 * computer. The family service (oculus-family) does the asking and, once approved, answers polkit itself; all it
 * needs from here is which prompt this is. */
public class Ag.FamilyAsk : Gtk.Box {
    /* A parent approved: nothing more to type */
    public signal void approved ();

    private string cookie;
    private Family? family = null;
    /* The prompt is over: answers still on their way mean nothing */
    private bool closed = false;
    private ulong changed_id = 0;
    private Gtk.Button button;
    private Gtk.Spinner spinner;
    private Gtk.Label status;

    public FamilyAsk (string cookie) {
        this.cookie = cookie;
        orientation = VERTICAL;
        spacing = 6;
        margin_top = 6;
        visible = false;

        button = new Gtk.Button.with_label (_("Ask for Permission"));
        button.clicked.connect (() => ask.begin ());

        status = new Gtk.Label (null) {
            wrap = true,
            max_width_chars = 40,
            visible = false
        };
        spinner = new Gtk.Spinner () {
            visible = false,
            halign = CENTER
        };

        append (button);
        append (spinner);
        append (status);

        connect_service.begin ();
    }

    private async void connect_service () {
        try {
            var proxy = yield Bus.get_proxy<Family> (BusType.SYSTEM, "com.oculusdesktop.Family1",
                                                     "/com/oculusdesktop/Family1", DBusProxyFlags.DO_NOT_AUTO_START);
            if (((DBusProxy) proxy).g_name_owner == null) {
                return;
            }
            if (closed) {
                return;
            }
            family = proxy;
            changed_id = proxy.requests_changed.connect (() => update.begin ());
            yield update ();
        } catch (GLib.Error e) {
            debug ("No family service: %s", e.message);
        }
    }

    public void close () {
        closed = true;
        if (changed_id != 0) {
            family.disconnect (changed_id);
            changed_id = 0;
        }
    }

    private async void update () {
        if (family == null) {
            return;
        }
        try {
            show_state (yield family.prepare_prompt (cookie));
        } catch (GLib.Error e) {
            debug ("Cannot ask a parent: %s", e.message);
        }
    }

    private async void ask () {
        button.sensitive = false;
        try {
            yield family.ask_permission (cookie);
            yield update ();
        } catch (GLib.Error e) {
            DBusError.strip_remote_error (e);
            status.label = e.message;
            status.visible = true;
            button.sensitive = true;
        }
    }

    private void show_state (string state) {
        // Several changes in a row each ask, and each may hear "approved"
        if (closed) {
            return;
        }
        if (state == "approved") {
            close ();
            approved ();
            return;
        }
        visible = state != "none" && state != "";
        button.visible = state == "ask";
        button.sensitive = true;
        spinner.visible = spinner.spinning = state == "waiting";
        status.visible = state == "waiting" || state == "declined";
        if (state == "waiting") {
            status.label = _("Waiting for a parent… You can close this; you will be told when they answer.");
        } else if (state == "declined") {
            status.label = _("Your parent said no.");
        }
    }
}
