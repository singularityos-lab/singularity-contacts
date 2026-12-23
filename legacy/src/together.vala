namespace Singularity.Apps.Contacts {

    public class BookTogether : Object {
        public const string KIND = "Contacts";

        public Singularity.Collab.Session session { get; private set; }
        public bool hosting { get; private set; }
        public bool read_only { get; private set; default = false; }
        public AddressBook? source { get; private set; default = null; }
        public SharedBook? book { get; private set; default = null; }
        private Singularity.Collab.Record record;
        internal Singularity.Collab.Document cards;
        private ulong source_id = 0;

        public signal void ended ();

        private BookTogether (string title, bool hosting) {
            this.hosting = hosting;
            record = new Singularity.Collab.Record ();
            cards = new Singularity.Collab.Document ();
            record.add ("cards", cards);
            session = new Singularity.Collab.Session (KIND, title, record);
            session.closed.connect (() => {
                detach ();
                ended ();
            });
        }

        public static BookTogether host (AddressBook book, bool view_only) {
            var t = new BookTogether (book.name, true);
            t.source = book;
            t.read_only = view_only || book.read_only;
            t.cards.load_values (current_cards (book));
            t.source_id = book.changed.connect (() => t.cards.update (current_cards (book)));
            t.cards.changed.connect ((key, value, author) => t.apply_to_source.begin (key, value));
            return t;
        }

        public static BookTogether join (string session_id, string title, string snapshot, string role, string from) {
            var t = new BookTogether (title, false);
            t.read_only = role == "view";
            t.record.load (snapshot);
            t.session.join (session_id, from);
            t.book = new SharedBook (t, session_id, title, from);
            t.cards.changed.connect (() => t.book.load.begin ());
            return t;
        }

        private static Gee.Map<string, string> current_cards (AddressBook book) {
            var map = new Gee.HashMap<string, string> ();
            foreach (var c in book.contacts) {
                if (c.uid != "") map[c.uid] = VCard.serialize (c, false);
            }
            return map;
        }

        private async void apply_to_source (string uid, string? card) {
            if (source == null || read_only) return;
            Contact? existing = null;
            foreach (var c in source.contacts) {
                if (c.uid == uid) existing = c;
            }
            try {
                if (card == null) {
                    if (existing != null) yield source.remove (existing);
                    return;
                }
                var c = VCard.parse_one (card);
                if (c.uid != uid) return;
                if (existing != null) {
                    c.href = existing.href;
                    c.etag = existing.etag;
                }
                yield source.save (c);
            } catch (Error e) {
                warning ("together: %s", e.message);
            }
        }

        public async void stop () {
            detach ();
            yield session.stop ();
        }

        private void detach () {
            if (source != null && source_id != 0) source.disconnect (source_id);
            source_id = 0;
        }
    }

    public class SharedBook : AddressBook {
        private unowned BookTogether together;

        public SharedBook (BookTogether together, string session_id, string title, string from) {
            this.together = together;
            id = "collab-" + session_id;
            name = title;
            icon = "system-users-symbolic";
            account_name = _("Shared by %s").printf (from);
            read_only = together.read_only;
            load.begin ();
        }

        public override async void load () {
            var list = new Gee.ArrayList<Contact> ();
            foreach (var e in together.cards.values ().entries) {
                var c = VCard.parse_one (e.value);
                if (c.uid != e.key) continue;
                c.source_id = id;
                list.add (c);
            }
            contacts = list;
            changed ();
        }

        public override async void save (Contact c) throws Error {
            if (read_only) throw new BookError.READ_ONLY (_("Only the owner can change this address book"));
            if (c.uid == "") c.uid = Uuid.string_random ();
            c.source_id = id;
            together.cards.set (c.uid, VCard.serialize (c, false));
            replace (c);
            changed ();
        }

        public override async void remove (Contact c) throws Error {
            if (read_only) throw new BookError.READ_ONLY (_("Only the owner can change this address book"));
            together.cards.remove (c.uid);
            for (int i = 0; i < contacts.size; i++) {
                if (contacts[i].uid == c.uid) {
                    contacts.remove_at (i);
                    break;
                }
            }
            changed ();
        }
    }
}
