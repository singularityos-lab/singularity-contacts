namespace Singularity.Apps.Contacts {

    [DBus (name = "dev.sinty.Collab.Contacts1")]
    public class ContactsCollabBus : Object {
        private unowned ContactsApp app;

        public ContactsCollabBus (ContactsApp app) {
            this.app = app;
        }

        public void receive (string title, string payload, string from) throws Error {
            var list = VCard.parse (payload);
            if (list.size == 0) throw new IOError.INVALID_DATA ("not a contact");
            app.import_received (list);
        }

        public void join (string session, string title, string snapshot, string role, string from) throws Error {
            app.join_together (session, title, snapshot, role, from);
        }
    }
}
