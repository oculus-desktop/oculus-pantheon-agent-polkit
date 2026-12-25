/*-
 * Copyright (c) 2015-2026 elementary, Inc. (https://elementary.io)
 * Copyright (C) 2015-2016 Ikey Doherty <ikey@solus-project.com>
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU Lesser General Public License as published by
 * the Free Software Foundation, either version 2.1 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public License
 * along with this program. If not, see <http://www.gnu.org/licenses/>.
 *
 * Authored by: Adam Bieńkowski <donadigos159@gmail.com>
 */

/*
 * Code based on budgie-desktop:
 * https://github.com/solus-project/budgie-desktop
 */

public class Ag.PolkitDialog : PortalDialog {
    public signal void done ();
    public bool was_canceled = false;

    private PolkitAgent.Session? pk_session = null;
    private Polkit.Identity? pk_identity = null;
    private unowned Cancellable cancellable;

    private ulong error_signal_id;
    private ulong request_signal_id;
    private ulong info_signal_id;
    private ulong complete_signal_id;

    private unowned List<Polkit.Identity?>? idents;
    private string cookie;
    private bool canceling = false;
    private bool finished = false;

    private Gtk.Revealer feedback_revealer;
    private Gtk.Label password_feedback;
    private Gtk.PasswordEntry password_entry;
    private Gtk.ComboBox idents_combo;
    private FamilyAsk family_ask;

    public PolkitDialog (string message, string icon_name, Polkit.Details details, string _cookie,
                         List<Polkit.Identity?>? _idents, GLib.Cancellable _cancellable) {
        idents = _idents;
        cookie = _cookie;
        cancellable = _cancellable;
        cancellable.cancelled.connect (cancel);

        title = _("Authentication Required");
        secondary_text = message;
        // Oculus Desktop: an app's access is drawn from its parts (oculus-app-services), in our words around the app's
        var access = app_access (details);

        password_entry = new Gtk.PasswordEntry () {
            activates_default = true,
            hexpand = true,
            show_peek_icon = true
        };

        password_feedback = new Gtk.Label (null) {
            justify = RIGHT,
            max_width_chars = 40,
            wrap = true,
            xalign = 1
        };
        password_feedback.add_css_class (Granite.CssClass.ERROR);

        feedback_revealer = new Gtk.Revealer () {
            child = password_feedback
        };

        idents_combo = new Gtk.ComboBox () {
            hexpand = true
        };
        idents_combo.changed.connect (on_ident_changed);

        Gtk.CellRenderer renderer = new Gtk.CellRendererPixbuf ();
        idents_combo.pack_start (renderer, false);
        idents_combo.add_attribute (renderer, "icon-name", 0);

        renderer = new Gtk.CellRendererText ();
        renderer.xpad = 6;
        idents_combo.pack_start (renderer, true);
        idents_combo.add_attribute (renderer, "text", 1);
        idents_combo.set_id_column (1);

        var credentials_box = new Gtk.Box (VERTICAL, 6);
        if (access != null) {
            credentials_box.append (access);
        }
        credentials_box.append (idents_combo);
        credentials_box.append (password_entry);
        credentials_box.append (feedback_revealer);

        family_ask = new FamilyAsk (cookie);
        family_ask.approved.connect (on_parent_approved);
        credentials_box.append (family_ask);

        secondary_icon = new ThemedIcon ("dialog-password");

        if (icon_name != "" && Gtk.IconTheme.get_for_display (Gdk.Display.get_default ()).has_icon (icon_name)) {
            primary_icon = new ThemedIcon (icon_name);
        }

        allow_label = _("Authenticate");
        cancel_label = _("Cancel");
        content = credentials_box;
        focus_widget = password_entry;
        resizable = false;

        update_idents ();
        select_session ();

        response.connect ((response) => {
            switch (response) {
                case ALLOW:
                    authenticate ();
                    break;
                case CANCEL:
                case DELETE_EVENT:
                    cancel ();
                    break;
            }
        });
    }

    /* The box for a prompt the app services host described, replacing the plain message; null for any other. polkit
     * takes such details from root alone, so they are the host's. */
    private Gtk.Widget? app_access (Polkit.Details details) {
        var app = details.lookup ("oculus.app-name");
        var name = details.lookup ("oculus.grant-name");
        if (app == null || name == null) {
            return null;
        }
        secondary_text = _("%s asks for access.").printf (app);

        var box = new Gtk.Box (VERTICAL, 3) {
            margin_bottom = 6
        };
        box.append (access_line (_("The app says: %s. %s").printf (name,
                                                                   details.lookup ("oculus.grant-description"))));
        var capabilities = details.lookup ("oculus.capabilities") ?? "";
        if (capabilities != "") {
            box.append (access_line (_("It will be able to:")));
            foreach (unowned var entry in capabilities.split ("\n")) {
                var parts = entry.split ("\t", 2);
                if (parts.length == 2) {
                    box.append (access_line ("• %s (%s)".printf (power (parts[0], parts[1]), parts[0])));
                }
            }
        }
        if (details.lookup ("oculus.keeps") == "yes") {
            var keeps = access_line (_("This app will keep this access and won’t ask again until you remove it in Security & Privacy."));
            keeps.add_css_class (Granite.CssClass.WARNING);
            box.append (keeps);
        }
        return box;
    }

    private static Gtk.Label access_line (string text) {
        return new Gtk.Label (text) {
            wrap = true,
            max_width_chars = 50,
            xalign = 0
        };
    }

    private static string power (string capability, string words) {
        switch (capability) {
            case "CAP_SYS_ADMIN":
                return _("Do anything an administrator can");
            case "CAP_SETUID":
            case "CAP_SETGID":
                return _("Act as any account, including the administrator");
            case "CAP_DAC_OVERRIDE":
                return _("Change files in its folders, whoever they belong to");
            case "CAP_DAC_READ_SEARCH":
                return _("Read files in its folders, whoever they belong to");
            case "CAP_CHOWN":
                return _("Change who owns files in its folders");
            case "CAP_FOWNER":
                return _("Change the permissions of files in its folders");
            case "CAP_NET_ADMIN":
                return _("Change how the computer connects to networks");
            case "CAP_NET_BIND_SERVICE":
                return _("Offer services on the network");
            default:
                return words;
        }
    }

    private void update_idents () {
        var model = new Gtk.ListStore (3, typeof (string), typeof (string), typeof (Polkit.Identity));
        Gtk.TreeIter iter;

        int length = 0;
        int active = 0;

        string? target_user = null;

        foreach (unowned Polkit.Identity? ident in idents) {
            if (ident == null) {
                continue;
            }

            string name = ident.to_string ();

            if (ident is Polkit.UnixUser) {
                unowned Posix.Passwd? pwd = Posix.getpwuid (((Polkit.UnixUser)ident).get_uid ());
                if (pwd != null) {
                    string pw_name = pwd.pw_name;
                    if (target_user == null && length < 2) {
                        target_user = pw_name;
                    }

                    name = pw_name;
                }
            } else if (ident is Polkit.UnixGroup) {
                unowned Posix.Group? gwd = Posix.getgrgid (((Polkit.UnixGroup)ident).get_gid ());
                if (gwd != null) {
                    name = _("Group: %s").printf (gwd.gr_name);
                }
            }

            model.append (out iter);
            model.set (iter, 0, "avatar-default-symbolic", 1, name, 2, ident);

            if (name == Environment.get_user_name ()) {
                active = length;
            }

            length++;
        }

        idents_combo.set_model (model);
        idents_combo.active = active;

        if (length < 2) {
            if (target_user == Environment.get_user_name ()) {
                idents_combo.visible = false;
            } else {
                idents_combo.sensitive = false;
            }
        }
    }

    private void select_session () {
        if (pk_session != null) {
            deselect_session ();
        }

        pk_session = new PolkitAgent.Session (pk_identity, cookie);
        error_signal_id = pk_session.show_error.connect (on_pk_show_error);
        complete_signal_id = pk_session.completed.connect (on_pk_session_completed);
        request_signal_id = pk_session.request.connect (on_pk_request);
        info_signal_id = pk_session.show_info.connect (on_pk_show_info);
        pk_session.initiate ();
    }

    private void deselect_session () {
        if (pk_session != null) {
            SignalHandler.disconnect (pk_session, error_signal_id);
            SignalHandler.disconnect (pk_session, complete_signal_id);
            SignalHandler.disconnect (pk_session, request_signal_id);
            SignalHandler.disconnect (pk_session, info_signal_id);
            pk_session = null;
        }
    }

    private void authenticate () {
        if (pk_session == null) {
            select_session ();
        }

        feedback_revealer.reveal_child = false;

        sensitive = false;
        pk_session.response (password_entry.get_text ());
    }

    /* `done` resumes the agent, which may happen only once */
    private void finish () {
        if (!finished) {
            finished = true;
            done ();
        }
    }

    private void cancel () {
        canceling = true;
        if (pk_session != null) {
            pk_session.cancel ();
        }

        debug ("Authentication cancelled");
        was_canceled = true;

        canceling = false;
        family_ask.close ();
        finish ();
    }

    /* The family service has answered polkit already: end our own attempt without it counting as a failure */
    private void on_parent_approved () {
        var session = pk_session;
        deselect_session ();
        if (session != null) {
            session.cancel ();
        }
        finish ();
    }

    private void on_ident_changed () {
        Gtk.TreeIter iter;

        if (!idents_combo.get_active_iter (out iter)) {
            deselect_session ();
            return;
        }

        var model = idents_combo.get_model ();
        if (model == null) {
            return;
        }

        model.get (iter, 2, out pk_identity, -1);
        select_session ();
    }

    private void on_pk_session_completed (bool authorized) {
        if (!authorized || cancellable.is_cancelled ()) {
            if (!canceling) {
                on_pk_show_error (_("Authentication failed. Please try again."));
            }

            deselect_session ();
            password_entry.set_text ("");
            select_session ();
            return;
        } else {
            family_ask.close ();
            finish ();
        }
        sensitive = true;
    }

    private void on_pk_request (string request, bool echo_on) {
        // Oculus Desktop: pam_oculus_pin (polkit-1 stack, local sessions only) asks "Password or PIN" when the account
        // has a PIN; the password prompt of the stack behind it asks "Password". Say what the field takes.
        if (request.has_prefix ("Password or PIN")) {
            password_entry.placeholder_text = _("Password or PIN");
            password_entry.tooltip_text = _("Password or PIN");
        } else {
            password_entry.placeholder_text = null;
            password_entry.tooltip_text = null;
        }
    }

    private void on_pk_show_error (string text) {
        var width = get_width ();
        var height = get_height ();

        var shake = new Adw.TimedAnimation (
            child, 0, -24, 70,
            new Adw.CallbackAnimationTarget ((val) => {
                child.allocate (
                    width, height, -1,
                    new Gsk.Transform ().translate (Graphene.Point () { x = (int) val })
                );
            })
        ) {
            easing = EASE_OUT_CIRC,
            reverse = true,
        };
        shake.play ();

        int repeat_count = 0;
        ulong iterate = 0;
        iterate = shake.done.connect (() => {
            if (repeat_count == 4) {
                feedback_revealer.reveal_child = true;
                password_feedback.label = text;
                sensitive = true;
                password_entry.grab_focus ();
                shake.disconnect (iterate);
                return;
            }

            shake.value_to = -1 * shake.value_to;
            shake.play ();
            repeat_count++;
        });
    }

    private void on_pk_show_info (string text) {
        info (text);
    }
}
