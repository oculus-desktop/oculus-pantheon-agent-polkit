// Stands in for libpolkit-agent: records what the dialog asks of a session and lets a test answer it

namespace PolkitAgent {
    public abstract class Listener : Object {
        public abstract async bool initiate_authentication (
            string action_id, string message, string icon_name, Polkit.Details details, string cookie,
            GLib.List<Polkit.Identity> identities, GLib.Cancellable? cancellable
        ) throws Polkit.Error;
    }

    public class Session : Object {
        public static Session? latest = null;
        public static int started = 0;

        public Polkit.Identity identity { get; construct; }
        public string cookie { get; construct; }
        public string? answer = null;
        public bool cancelled = false;

        public signal void completed (bool gained_authorization);
        public signal void request (string request, bool echo_on);
        public signal void show_error (string text);
        public signal void show_info (string text);

        public Session (Polkit.Identity identity, string cookie) {
            Object (identity: identity, cookie: cookie);
        }

        public void initiate () {
            latest = this;
            started++;
        }

        public void response (string response) {
            answer = response;
        }

        public void cancel () {
            cancelled = true;
        }
    }
}
