import Foundation

/// The small set of pictures an answer can call up. A picture appears only when one of its words was said, and was
/// said to name something. "I want to book a table" isn't about a book.
public enum Vocabulary {
    /// Something the idea is about, drawn as one object in the scenes.
    public struct Motif: Equatable, Sendable {
        /// The word that called it up, as the person said it.
        public let word: String
        public let symbol: String
    }

    /// A forbidden action, drawn struck out.
    public struct Barrier: Equatable, Sendable {
        public let symbol: String
        /// Whether the scene has to draw the stroke, because the symbol has none of its own.
        public let needsStroke: Bool
    }

    /// Each word is here for its everyday sense, and only if that's nearly always the one meant. "Order", "event" and
    /// "tree" mean something else in too many projects.
    private static let things: [(symbol: String, words: Set<String>)] = [
        ("book.closed.fill", ["journal", "diary", "notebook", "logbook", "log", "scrapbook", "journaling"]),
        ("waveform", ["voice", "audio", "podcast", "recording", "sound", "speech", "dictation", "microphone"]),
        ("figure.hiking", ["hike", "hiker", "hiking", "backpacker", "backpacking"]),
        ("music.note", ["music", "musician", "song", "melody", "guitar", "guitarist", "piano", "pianist", "violin", "violinist", "band", "chord", "choir", "drummer", "rehearsal", "playlist"]),
        ("book.fill", ["book", "novel", "novelist", "reader", "reading", "chapter", "story", "poem", "poet"]),
        ("note.text", ["note", "notes", "writer", "writing", "essay", "memo", "draft"]),
        ("camera.fill", ["photo", "photograph", "photographer", "picture", "camera", "image", "snapshot"]),
        ("film.fill", ["video", "film", "movie", "footage"]),
        ("fork.knife", ["recipe", "cook", "cooking", "kitchen", "meal", "food", "dinner", "lunch", "restaurant", "ingredient", "chef", "baker", "baking", "bread"]),
        ("cup.and.saucer.fill", ["coffee", "tea", "cafe", "barista"]),
        ("leaf.fill", ["garden", "gardener", "gardening", "plant", "seeds", "crops", "flower", "vegetable", "farm", "farmer", "farming", "compost"]),
        ("pawprint.fill", ["dog", "cat", "pet", "animal", "puppy", "vet", "horse"]),
        ("creditcard.fill", ["budget", "budgeting", "money", "expense", "invoice", "invoicing", "bill", "payment", "finance", "spending", "receipt", "bank", "rent", "tax"]),
        ("cart.fill", ["shop", "shopping", "grocery", "groceries", "purchase", "shopper", "orders"]),
        ("calendar", ["calendar", "schedule", "scheduling", "appointment", "booking", "meeting", "reservation", "shift", "rota"]),
        ("checklist", ["task", "todo", "checklist", "chore", "list", "habit", "routine"]),
        ("envelope.fill", ["email", "mail", "inbox", "letter", "newsletter", "postcard"]),
        ("bubble.left.and.bubble.right.fill", ["message", "messaging", "chat", "conversation", "comment", "reply", "forum"]),
        ("iphone", ["phone", "iphone", "mobile"]),
        ("map.fill", ["map", "route", "location", "neighborhood", "neighbourhood"]),
        ("airplane", ["travel", "traveler", "traveller", "trip", "flight", "vacation", "holiday", "itinerary", "airport"]),
        ("car.fill", ["car", "driver", "driving", "parking", "vehicle", "garage", "mechanic"]),
        ("bicycle", ["bike", "bicycle", "cycling", "cyclist", "biking"]),
        ("tram.fill", ["train", "commute", "commuter", "commuting", "transit", "subway", "tram"]),
        ("figure.run", ["runner", "marathon", "jogger", "jogging"]),
        ("dumbbell.fill", ["workout", "gym", "fitness", "exercise", "lifter", "coach"]),
        ("cross.case.fill", ["health", "medication", "medicine", "doctor", "nurse", "patient", "clinic", "symptom", "pill", "therapist"]),
        ("graduationcap.fill", ["classroom", "student", "teacher", "school", "lesson", "homework", "course", "tutor", "tutoring", "study", "studying", "exam", "learner"]),
        ("figure.2.and.child.holdinghands", ["family", "parent", "parenting", "kid", "child", "children", "baby", "toddler", "grandparent"]),
        ("gamecontroller.fill", ["game", "gamer", "gaming", "player", "puzzle", "chess"]),
        ("terminal.fill", ["code", "coder", "coding", "developer", "programmer", "repo", "repository", "api", "terminal", "command", "cli", "compiler", "database", "deploy", "bug"]),
        ("chart.bar.fill", ["data", "chart", "report", "dashboard", "metric", "analytics", "statistic", "spreadsheet", "analyst"]),
        ("doc.text.fill", ["document", "contract", "form", "paper", "file", "proposal", "resume", "lawyer"]),
        ("house.fill", ["home", "house", "apartment", "renter", "landlord", "tenant", "roommate"]),
        ("person.3.fill", ["team", "teammate", "group", "club", "community", "volunteer", "volunteering", "crew", "neighbor", "neighbour"]),
        ("cloud.sun.fill", ["weather", "rain", "storm", "temperature"]),
        ("wrench.and.screwdriver.fill", ["repair", "fix", "maintenance", "handyman", "plumber"]),
        ("shippingbox.fill", ["inventory", "warehouse", "shipment", "package", "parcel", "delivery"]),
        ("moon.stars.fill", ["sleep", "night", "dream", "stargazer", "stargazing", "astronomy", "telescope", "moon", "bedtime"]),
        ("character.book.closed.fill", ["language", "translation", "vocabulary", "word", "dictionary", "grammar", "flashcard"]),
        ("paintpalette.fill", ["art", "artist", "drawing", "painting", "painter", "sketch", "color", "colour", "design", "designer", "illustration"]),
        ("scissors", ["knitting", "knitter", "crochet", "sewing", "quilt", "craft", "fabric", "stitch"]),
        ("party.popper.fill", ["wedding", "party", "birthday", "celebration", "guest"]),
        ("sailboat.fill", ["boat", "sail", "sailor", "sailing", "surf", "surfer", "ocean", "sea", "kayak", "harbor", "harbour"]),
        ("fish.fill", ["fish", "fishing", "angler", "aquarium"]),
        ("tree.fill", ["trees", "forest", "park", "camper", "camping", "campsite"]),
        ("gift.fill", ["gift", "wishlist"]),
        ("heart.fill", ["donation", "charity", "caregiver", "friend", "love"]),
        ("key.fill", ["password", "passcode", "login", "secret"]),
        ("timer", ["timer", "clock", "stopwatch", "reminder", "alarm"]),
        ("lightbulb.fill", ["lamp", "bulb"]),
        ("ticket.fill", ["ticket", "concert", "theater", "theatre", "cinema", "museum"]),
    ]

    private static let symbols = Dictionary(things.flatMap { thing in thing.words.map { ($0, thing.symbol) } }) { first, _ in first }

    /// Two words that mean something other than what either would be drawn as.
    private static let sayings: Set<String> = [
        "of course", "third party", "first party", "other word", "the art", "form of", "in flight", "round trip", "hot dog", "rate hike", "price hike", "fare hike", "rent hike", "pay hike", "tax hike",
        "user story", "test runner", "task runner", "job runner", "ci runner", "build runner", "hosted runner", "screen reader", "card reader", "media player", "game mechanic", "device driver", "test driver", "database driver",
        "health check", "home page", "home screen", "home directory", "home folder", "home button", "home tab", "data warehouse", "continuous delivery", "random forest", "car park", "theme park",
        "parent process", "parent directory", "parent node", "parent class", "child process", "child node", "child class", "child element", "hash map", "source map", "api route",
        "docker image", "container image", "disk image", "system image", "base image", "error budget", "time budget", "performance budget", "food bank", "blood bank", "power bank", "question bank",
        "zip code", "postal code", "area code", "dress code", "qr code", "promo code", "discount code", "coupon code", "color code", "power plant", "server farm", "meter reading", "sensor reading", "keep track", "lose track", "on call", "in line", "at hand", "by hand", "in hand",
        "audit trail", "paper trail", "data trail", "money trail", "boot camp", "training camp",
    ]

    static let barriers: [(symbol: String, needsStroke: Bool, words: Set<String>)] = [
        ("trash.slash.fill", false, ["delete", "lose", "erase", "overwrite", "forget", "discard", "destroy", "wipe"]),
        ("location.slash.fill", false, ["location", "gps", "whereabouts", "address"]),
        ("bell.slash.fill", false, ["notification", "notify", "interrupt", "interruption", "alert", "ping", "nag", "buzz", "remind", "distract"]),
        ("megaphone.fill", true, ["ad", "ads", "advert", "advertise", "advertising", "promote", "spam"]),
        ("mic.slash.fill", false, ["record", "listen", "eavesdrop", "microphone"]),
        ("icloud.slash.fill", false, ["cloud", "upload", "sync", "syncing", "server", "backup"]),
        ("wifi.slash", false, ["internet", "network", "online", "connection", "wifi"]),
        ("eye.slash.fill", false, ["track", "tracking", "spy", "watch", "see", "show", "reveal", "expose", "surveil"]),
        ("speaker.slash.fill", false, ["sound", "noise", "loud", "play", "beep", "autoplay"]),
        ("creditcard.fill", true, ["charge", "pay", "sell", "subscription", "bill", "cost", "money", "spend", "buy"]),
        ("tortoise.fill", true, ["slow", "lag", "wait", "stall"]),
        ("exclamationmark.triangle.fill", true, ["crash", "break", "freeze", "corrupt", "fail", "lock"]),
        ("envelope.fill", true, ["email", "mail", "message"]),
        ("paperplane.fill", true, ["share", "send", "post", "publish", "leak", "forward"]),
    ]

    /// To be forbidden these is to be told to go on with something. Struck out, the bell in "never miss a notification" would say the opposite.
    private static let hindrances: Set<String> = ["stop", "miss", "skip", "hide", "block", "drop", "ignore", "pause", "mute", "delay", "prevent", "refuse", "withhold"]
    /// What something can leave when it's sent away. "Leave the oven on" sends nothing.
    private static let holders: Set<String> = ["phone", "laptop", "computer", "device", "machine", "mac", "server", "house", "home", "building", "network", "company", "team", "school", "country"]

    /// Words for whoever it's for. A picture of what they'd use says more, so these come second.
    private static let people: Set<String> = [
        "hiker", "backpacker", "musician", "guitarist", "pianist", "violinist", "drummer", "singer", "dancer", "actor", "novelist", "reader", "poet", "writer", "author", "journalist", "photographer", "filmmaker",
        "chef", "baker", "cook", "barista", "bartender", "waiter", "gardener", "farmer", "vet", "shopper", "traveler", "traveller", "tourist", "visitor", "driver", "mechanic", "cyclist", "commuter", "pilot", "passenger",
        "runner", "jogger", "swimmer", "climber", "skier", "walker", "athlete", "coach", "trainer", "lifter", "doctor", "nurse", "dentist", "pharmacist", "patient", "therapist", "paramedic", "firefighter",
        "student", "teacher", "tutor", "learner", "beginner", "newcomer", "graduate", "intern", "apprentice", "parent", "mom", "mum", "mother", "dad", "father", "kid", "child", "children", "baby", "toddler", "teenager", "teen",
        "grandparent", "grandma", "grandpa", "son", "daughter", "wife", "husband", "partner", "couple", "sibling", "brother", "sister", "man", "men", "woman", "women", "boy", "girl", "adult", "senior", "elder",
        "gamer", "player", "coder", "developer", "programmer", "engineer", "tester", "reviewer", "maintainer", "contributor", "admin", "administrator", "operator", "analyst", "scientist", "researcher", "lawyer", "accountant",
        "manager", "boss", "founder", "owner", "employee", "colleague", "coworker", "worker", "freelancer", "contractor", "recruiter", "candidate", "applicant", "hires", "clerk", "cashier", "seller", "buyer", "customer", "clients",
        "users", "member", "subscriber", "organizer", "organiser", "renter", "landlord", "tenant", "roommate", "resident", "citizen", "immigrant", "refugee", "team", "teammate", "volunteer", "crew", "neighbor", "neighbour",
        "plumber", "electrician", "carpenter", "handyman", "builder", "artist", "painter", "designer", "illustrator", "knitter", "quilter", "collector", "hobbyist", "maker", "librarian", "birder", "birdwatcher",
        "guest", "sailor", "surfer", "angler", "camper", "caregiver", "friend", "family", "stargazer", "person", "people",
    ]

    static func isThing(_ word: String) -> Bool { symbols[word] != nil }

    static func isPerson(_ token: Words.Token) -> Bool { token.isNamed && (people.contains(token.lemma) || people.contains(token.lower)) }

    /// Whether the words around this one turn it into something else.
    static func isSaying(_ token: Words.Token, after previous: Words.Token?, before next: Words.Token?) -> Bool {
        (previous.map { sayings.contains("\($0.lemma) \(token.lemma)") || sayings.contains("\($0.lower) \(token.lemma)") } ?? false)
            || (next.map { sayings.contains("\(token.lemma) \($0.lemma)") } ?? false)
    }

    /// The first thing they named that has a picture, or failing that, whoever they named.
    static func motif(in words: Words) -> Motif? {
        let named = words.tokens.filter(\.isNamed)
        for wantsPerson in [false, true] {
            for token in named where isPerson(token) == wantsPerson {
                if let symbol = symbol(for: token) { return Motif(word: token.text, symbol: symbol) }
            }
        }
        return nil
    }

    /// Letters are as likely to be learned as sent, and readings to come off a meter.
    private static let ambiguous: Set<String> = ["letters", "readings"]

    private static func symbol(for token: Words.Token) -> String? {
        // "Training a puppy" comes back to a train, so a word like that has to be here as it is.
        symbols[token.lower] ?? (token.lower.hasSuffix("ing") || ambiguous.contains(token.lower) ? nil : symbols[token.lemma])
    }

    static func symbol(for tokens: [Words.Token], kind: Phrase.Kind) -> String {
        if let symbol = tokens.lazy.filter(\.isNamed).compactMap(symbol).first { return symbol }
        return switch kind {
        case .person: "person.fill"
        case .outcome: "flag.fill"
        case .time: "calendar"
        case .limit: "hand.raised.fill"
        case .subject, .detail: "bookmark.fill"
        }
    }

    /// Words for something else when they name a thing. To share health records isn't to record anything, just as sounding rude makes no sound.
    private static let acts: Set<String> = ["record", "watch", "show", "play", "post", "share", "charge", "track", "lock", "break", "leave", "wait", "stop", "drop", "block", "delay"]

    /// What stands for a forbidden action. One it doesn't know gets a raised hand and no claim about what it is.
    static func barrier(for tokens: [Words.Token]) -> Barrier {
        let said = tokens.enumerated().filter { !($0.element.isVerb && $0.element.lemma == "sound") && ($0.offset == 0 || !$0.element.isNoun || !acts.contains($0.element.lemma)) }.map(\.element.lemma)
        // "Never forget to remind me" is as much of a reminder as "never stop reminding me".
        let isGoingOn = said.contains(where: hindrances.contains) || zip(said, said.dropFirst()).contains { ["fail", "forget"].contains($0) && $1 == "to" }
        if isGoingOn { return unknown }
        for entry in barriers where said.contains(where: entry.words.contains) {
            return Barrier(symbol: entry.symbol, needsStroke: entry.needsStroke)
        }
        return said.contains("leave") && said.contains(where: holders.contains) ? Barrier(symbol: "paperplane.fill", needsStroke: true) : unknown
    }

    /// Whether what stands for a forbidden action comes without a stroke through it, so one has to be drawn.
    public static func needsStroke(_ symbol: String) -> Bool { barriers.contains { $0.symbol == symbol && $0.needsStroke } }

    /// A raised hand, which says only that there's a limit.
    static let unknown = Barrier(symbol: "hand.raised.fill", needsStroke: false)

    /// Where the hills are, when the answers say so.
    public enum Setting: Equatable, Sendable { case hills, trail, city }

    /// Any one of these is enough to say where it happens. It takes two of the ones that could mean something else.
    private static let places: [(setting: Setting, certain: Set<String>, likely: Set<String>)] = [
        (.trail, ["hike", "hiker", "hiking", "backpacker", "backpacking", "trailhead", "wilderness", "mountaineer", "mountaineering", "camping", "campsite", "campground"],
         ["trail", "forest", "mountain", "woods", "camp", "camper", "summit", "ridge", "ranger", "outdoors", "river"]),
        (.city, ["city", "downtown", "apartment", "neighborhood", "neighbourhood", "subway", "commute", "commuter", "landlord", "renter", "tram", "urban"],
         ["street", "office", "bus", "tenant", "building", "sidewalk", "pavement", "traffic", "train", "roommate"]),
    ]

    static func setting(in tokens: [Words.Token]) -> Setting {
        let said = tokens.filter { !$0.isSaying }
        func finds(_ words: Set<String>) -> Set<String> { Set(said.compactMap { words.contains($0.lower) ? $0.lower : words.contains($0.lemma) ? $0.lemma : nil }) }
        for place in places where !finds(place.certain).isEmpty { return place.setting }
        for place in places where finds(place.likely).count > 1 { return place.setting }
        return .hills
    }
}
