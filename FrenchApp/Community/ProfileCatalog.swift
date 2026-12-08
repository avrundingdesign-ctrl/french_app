import Foundation

// MARK: - Steckbrief (Bumble-artige „Basics" und „Mehr über mich")

/// Alle optionalen Profilangaben in einem Wert. Liegt in CloudKit als ein
/// JSON-Feld (`details`) — so kommen neue Angaben ohne Schemaänderung dazu.
///
/// Dekodiert jedes Feld einzeln und tolerant: Fehlt ein Schlüssel oder kennt
/// eine ältere App-Version einen Enum-Wert nicht, fällt nur dieses Feld auf
/// den Standard zurück, statt das ganze Profil unlesbar zu machen.
struct ProfileDetails: Codable, Equatable {
    // Basics
    var birthDate: Date?
    var gender: Gender?
    var pronouns: Pronouns?
    var city = ""
    var hometown = ""
    var jobTitle = ""
    var workplace = ""
    var school = ""
    var educationLevel: EducationLevel?

    // Tandem
    /// Niveau in der Lernsprache.
    var learningLevel: LanguageLevel?
    var lookingFor: [LookingFor] = []
    var goals: [LearningGoal] = []
    var correction: CorrectionStyle?
    var availability: [ChatTime] = []
    var chatStyles: [ChatStyle] = []
    /// Weitere Sprachen (Schlüssel aus `OtherLanguageCatalog`).
    var otherLanguages: [String] = []

    // Prompts
    var prompts: [ProfilePrompt] = []

    // Mehr über mich
    var starSign: StarSign?
    var pets: Pets?
    var personality: Personality?
    var exercise: FitnessHabit?

    init() {}

    private enum CodingKeys: String, CodingKey {
        case birthDate, gender, pronouns, city, hometown, jobTitle, workplace, school, educationLevel
        case learningLevel, lookingFor, goals, correction, availability, chatStyles, otherLanguages
        case prompts, starSign, pets, personality, exercise
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys) -> T? {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? nil
        }
        /// Listen elementweise, damit ein unbekannter Eintrag nicht alle kippt.
        func list<T: RawRepresentable>(_ key: CodingKeys) -> [T] where T.RawValue == String {
            let raw: [String] = value(key) ?? []
            return raw.compactMap(T.init(rawValue:))
        }
        func option<T: RawRepresentable>(_ key: CodingKeys) -> T? where T.RawValue == String {
            let raw: String? = value(key)
            return raw.flatMap(T.init(rawValue:))
        }

        birthDate = value(.birthDate)
        gender = option(.gender)
        pronouns = option(.pronouns)
        city = value(.city) ?? ""
        hometown = value(.hometown) ?? ""
        jobTitle = value(.jobTitle) ?? ""
        workplace = value(.workplace) ?? ""
        school = value(.school) ?? ""
        educationLevel = option(.educationLevel)
        learningLevel = option(.learningLevel)
        lookingFor = list(.lookingFor)
        goals = list(.goals)
        correction = option(.correction)
        availability = list(.availability)
        chatStyles = list(.chatStyles)
        otherLanguages = value(.otherLanguages) ?? []
        prompts = value(.prompts) ?? []
        starSign = option(.starSign)
        pets = option(.pets)
        personality = option(.personality)
        exercise = option(.exercise)
    }

    /// JSON für das CloudKit-Feld `details`.
    func encodedJSON() -> String? {
        guard let data = try? JSONEncoder.profile.encode(self) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func decode(json: String?) -> ProfileDetails {
        guard let json, let data = json.data(using: .utf8),
              let details = try? JSONDecoder.profile.decode(ProfileDetails.self, from: data)
        else { return ProfileDetails() }
        return details
    }
}

extension JSONEncoder {
    static var profile: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }
}

extension JSONDecoder {
    static var profile: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

/// Gemeinsame Form der Auswahl-Angaben: Text + Emoji für Chips.
protocol ProfileOption: RawRepresentable, CaseIterable, Identifiable, Codable, Hashable
where RawValue == String {
    var label: String { get }
    var emoji: String { get }
}

extension ProfileOption {
    var id: String { rawValue }

    /// Mit Emoji nur, wenn es die Optionen unterscheidet — ein gleiches
    /// Symbol vor jedem Chip wäre bloß Rauschen.
    var chipText: String {
        Self.hasDistinctEmoji ? "\(emoji) \(label)" : label
    }

    static var hasDistinctEmoji: Bool {
        Set(allCases.map(\.emoji)).count > 1
    }
}

enum Gender: String, ProfileOption {
    case woman, man, nonBinary
    var label: String {
        switch self {
        case .woman: return "Frau"
        case .man: return "Mann"
        case .nonBinary: return "Nicht-binär"
        }
    }
    var emoji: String { "👤" }
}

enum Pronouns: String, ProfileOption {
    case sieIhr, erIhm, theyThem, elle, il, iel
    var label: String {
        switch self {
        case .sieIhr: return "sie/ihr"
        case .erIhm: return "er/ihm"
        case .theyThem: return "they/them"
        case .elle: return "elle"
        case .il: return "il"
        case .iel: return "iel"
        }
    }
    var emoji: String { "💬" }
}

enum EducationLevel: String, ProfileOption {
    case school, apprenticeship, studying, bachelor, master, doctorate
    var label: String {
        switch self {
        case .school: return "Schule"
        case .apprenticeship: return "Ausbildung"
        case .studying: return "Im Studium"
        case .bachelor: return "Bachelor"
        case .master: return "Master"
        case .doctorate: return "Promotion"
        }
    }
    var emoji: String { "🎓" }
}

/// Niveau in der Lernsprache — eigene Skala bis C2, unabhängig vom Kurs.
enum LanguageLevel: String, ProfileOption, Comparable {
    case a1, a2, b1, b2, c1, c2
    var short: String { rawValue.uppercased() }
    var label: String {
        switch self {
        case .a1: return "A1 · Einsteiger"
        case .a2: return "A2 · Grundlagen"
        case .b1: return "B1 · Mittelstufe"
        case .b2: return "B2 · Gute Mittelstufe"
        case .c1: return "C1 · Fortgeschritten"
        case .c2: return "C2 · Fast muttersprachlich"
        }
    }
    var emoji: String { "📈" }
    private var rank: Int { Self.allCases.firstIndex(of: self) ?? 0 }
    static func < (lhs: LanguageLevel, rhs: LanguageLevel) -> Bool { lhs.rank < rhs.rank }
}

enum LookingFor: String, ProfileOption {
    case tandem, friendship, penpal, culture, travelBuddy
    var label: String {
        switch self {
        case .tandem: return "Sprach-Tandem"
        case .friendship: return "Freundschaft"
        case .penpal: return "Brieffreundschaft"
        case .culture: return "Kulturaustausch"
        case .travelBuddy: return "Reisebekanntschaft"
        }
    }
    var emoji: String {
        switch self {
        case .tandem: return "🗣️"
        case .friendship: return "🤝"
        case .penpal: return "✉️"
        case .culture: return "🌍"
        case .travelBuddy: return "🧳"
        }
    }
}

enum LearningGoal: String, ProfileOption {
    case travel, career, studies, family, moving, culture, exam, fun
    var label: String {
        switch self {
        case .travel: return "Reisen"
        case .career: return "Beruf"
        case .studies: return "Studium"
        case .family: return "Familie & Partner"
        case .moving: return "Umzug"
        case .culture: return "Filme, Bücher & Musik"
        case .exam: return "Sprachprüfung"
        case .fun: return "Einfach aus Spaß"
        }
    }
    var emoji: String {
        switch self {
        case .travel: return "✈️"
        case .career: return "💼"
        case .studies: return "📚"
        case .family: return "❤️"
        case .moving: return "🏡"
        case .culture: return "🎬"
        case .exam: return "📝"
        case .fun: return "😄"
        }
    }
}

enum CorrectionStyle: String, ProfileOption {
    case always, important, onRequest, never
    var label: String {
        switch self {
        case .always: return "Korrigier mich ruhig immer"
        case .important: return "Nur wichtige Fehler"
        case .onRequest: return "Nur wenn ich frage"
        case .never: return "Lieber nicht korrigieren"
        }
    }
    var emoji: String { "✏️" }
}

enum ChatTime: String, ProfileOption {
    case mornings, lunch, evenings, weekends, spontaneous
    var label: String {
        switch self {
        case .mornings: return "Morgens"
        case .lunch: return "Mittags"
        case .evenings: return "Abends"
        case .weekends: return "Am Wochenende"
        case .spontaneous: return "Spontan"
        }
    }
    var emoji: String {
        switch self {
        case .mornings: return "🌅"
        case .lunch: return "🥪"
        case .evenings: return "🌙"
        case .weekends: return "📅"
        case .spontaneous: return "⚡️"
        }
    }
}

enum ChatStyle: String, ProfileOption {
    case text, voice, video, inPerson
    var label: String {
        switch self {
        case .text: return "Schreiben"
        case .voice: return "Sprachnachrichten"
        case .video: return "Videoanruf"
        case .inPerson: return "Persönlich treffen"
        }
    }
    var emoji: String {
        switch self {
        case .text: return "⌨️"
        case .voice: return "🎙️"
        case .video: return "📹"
        case .inPerson: return "☕️"
        }
    }
}

enum StarSign: String, ProfileOption {
    case aries, taurus, gemini, cancer, leo, virgo, libra, scorpio, sagittarius, capricorn, aquarius, pisces
    var label: String {
        switch self {
        case .aries: return "Widder"
        case .taurus: return "Stier"
        case .gemini: return "Zwillinge"
        case .cancer: return "Krebs"
        case .leo: return "Löwe"
        case .virgo: return "Jungfrau"
        case .libra: return "Waage"
        case .scorpio: return "Skorpion"
        case .sagittarius: return "Schütze"
        case .capricorn: return "Steinbock"
        case .aquarius: return "Wassermann"
        case .pisces: return "Fische"
        }
    }
    var emoji: String {
        switch self {
        case .aries: return "♈️"
        case .taurus: return "♉️"
        case .gemini: return "♊️"
        case .cancer: return "♋️"
        case .leo: return "♌️"
        case .virgo: return "♍️"
        case .libra: return "♎️"
        case .scorpio: return "♏️"
        case .sagittarius: return "♐️"
        case .capricorn: return "♑️"
        case .aquarius: return "♒️"
        case .pisces: return "♓️"
        }
    }
}

enum Pets: String, ProfileOption {
    case dog, cat, both, other, noPets, wantOne
    var label: String {
        switch self {
        case .dog: return "Hund"
        case .cat: return "Katze"
        case .both: return "Hund & Katze"
        case .other: return "Anderes Haustier"
        case .noPets: return "Keine Haustiere"
        case .wantOne: return "Hätte gern eins"
        }
    }
    var emoji: String {
        switch self {
        case .dog: return "🐶"
        case .cat: return "🐱"
        case .both: return "🐾"
        case .other: return "🐠"
        case .noPets: return "🚫"
        case .wantOne: return "🥺"
        }
    }
}

enum Personality: String, ProfileOption {
    case introvert, ambivert, extrovert
    var label: String {
        switch self {
        case .introvert: return "Eher introvertiert"
        case .ambivert: return "Irgendwo dazwischen"
        case .extrovert: return "Eher extrovertiert"
        }
    }
    var emoji: String {
        switch self {
        case .introvert: return "📖"
        case .ambivert: return "⚖️"
        case .extrovert: return "🎉"
        }
    }
}

enum FitnessHabit: String, ProfileOption {
    case active, sometimes, rarely
    var label: String {
        switch self {
        case .active: return "Sport: sehr aktiv"
        case .sometimes: return "Sport: ab und zu"
        case .rarely: return "Sport: selten"
        }
    }
    var emoji: String { "🏃" }
}

// MARK: - Prompts

/// Beantwortete Profilfrage — bis zu drei pro Profil.
struct ProfilePrompt: Codable, Equatable, Identifiable {
    /// Schlüssel der Frage aus `PromptCatalog`.
    var id: String
    var answer: String

    var question: String { PromptCatalog.question(for: id) }
}

struct PromptQuestion: Identifiable, Equatable {
    let id: String
    let text: String
    let category: String
}

enum PromptCatalog {
    static let questions: [PromptQuestion] = [
        // Sprache & Tandem
        PromptQuestion(id: "why_learning", text: "Ich lerne diese Sprache, weil …", category: "Sprache & Tandem"),
        PromptQuestion(id: "favorite_word", text: "Mein Lieblingswort in meiner Lernsprache ist …", category: "Sprache & Tandem"),
        PromptQuestion(id: "funniest_mistake", text: "Mein lustigster Sprachfehler war …", category: "Sprache & Tandem"),
        PromptQuestion(id: "good_partner", text: "Ich bin ein guter Tandem-Partner, weil …", category: "Sprache & Tandem"),
        PromptQuestion(id: "teach_you", text: "Von mir kannst du lernen …", category: "Sprache & Tandem"),
        PromptQuestion(id: "help_me", text: "Hilf mir bitte bei …", category: "Sprache & Tandem"),
        PromptQuestion(id: "dream_sentence", text: "Diesen Satz möchte ich irgendwann fehlerfrei sagen: …", category: "Sprache & Tandem"),
        // Über mich
        PromptQuestion(id: "perfect_sunday", text: "Ein perfekter Sonntag sieht so aus: …", category: "Über mich"),
        PromptQuestion(id: "make_me_laugh", text: "So bringst du mich zum Lachen: …", category: "Über mich"),
        PromptQuestion(id: "green_flag", text: "Eine Green Flag bei Menschen ist für mich …", category: "Über mich"),
        PromptQuestion(id: "unpopular_opinion", text: "Meine unpopuläre Meinung: …", category: "Über mich"),
        PromptQuestion(id: "proud_of", text: "Worauf ich gerade stolz bin: …", category: "Über mich"),
        PromptQuestion(id: "simple_pleasure", text: "Mein kleines Alltagsglück: …", category: "Über mich"),
        PromptQuestion(id: "two_truths", text: "Zwei Wahrheiten und eine Lüge: …", category: "Über mich"),
        // Kultur & Reisen
        PromptQuestion(id: "city_tip", text: "Mein Geheimtipp in meiner Stadt: …", category: "Kultur & Reisen"),
        PromptQuestion(id: "next_trip", text: "Meine nächste Reise geht nach …", category: "Kultur & Reisen"),
        PromptQuestion(id: "culture_surprise", text: "Was mich an der anderen Kultur überrascht hat: …", category: "Kultur & Reisen"),
        PromptQuestion(id: "recommend", text: "Diesen Film, dieses Buch oder dieses Lied musst du kennen: …", category: "Kultur & Reisen"),
        PromptQuestion(id: "comfort_food", text: "Mein Wohlfühlessen ist …", category: "Kultur & Reisen"),
        // Gespräch
        PromptQuestion(id: "talk_about", text: "Lass uns reden über …", category: "Gesprächsstarter"),
        PromptQuestion(id: "ask_me", text: "Frag mich unbedingt nach …", category: "Gesprächsstarter"),
        PromptQuestion(id: "debate", text: "Darüber diskutiere ich gern: …", category: "Gesprächsstarter"),
        PromptQuestion(id: "first_message", text: "Die beste erste Nachricht an mich: …", category: "Gesprächsstarter"),
    ]

    static var categories: [String] {
        var seen: [String] = []
        for question in questions where !seen.contains(question.category) {
            seen.append(question.category)
        }
        return seen
    }

    static func question(for id: String) -> String {
        questions.first { $0.id == id }?.text ?? id
    }
}

// MARK: - Interessen

struct Interest: Identifiable, Equatable, Hashable {
    let id: String
    let label: String
    let emoji: String

    var chipText: String { "\(emoji) \(label)" }
}

struct InterestCategory: Identifiable {
    let name: String
    let interests: [Interest]
    var id: String { name }
}

enum InterestCatalog {
    static let categories: [InterestCategory] = [
        InterestCategory(name: "Kreativ", interests: [
            Interest(id: "art", label: "Kunst", emoji: "🎨"),
            Interest(id: "photography", label: "Fotografie", emoji: "📷"),
            Interest(id: "writing", label: "Schreiben", emoji: "✍️"),
            Interest(id: "design", label: "Design", emoji: "🖌️"),
            Interest(id: "crafts", label: "Handwerken", emoji: "🧶"),
            Interest(id: "singing", label: "Singen", emoji: "🎤"),
            Interest(id: "dancing", label: "Tanzen", emoji: "💃"),
            Interest(id: "theatre", label: "Theater", emoji: "🎭"),
        ]),
        InterestCategory(name: "Sport & Draußen", interests: [
            Interest(id: "hiking", label: "Wandern", emoji: "🥾"),
            Interest(id: "running", label: "Laufen", emoji: "🏃"),
            Interest(id: "cycling", label: "Radfahren", emoji: "🚴"),
            Interest(id: "football", label: "Fußball", emoji: "⚽️"),
            Interest(id: "yoga", label: "Yoga", emoji: "🧘"),
            Interest(id: "climbing", label: "Klettern", emoji: "🧗"),
            Interest(id: "swimming", label: "Schwimmen", emoji: "🏊"),
            Interest(id: "sailing", label: "Segeln", emoji: "⛵️"),
            Interest(id: "skiing", label: "Skifahren", emoji: "⛷️"),
            Interest(id: "surfing", label: "Surfen", emoji: "🏄"),
            Interest(id: "gym", label: "Fitness", emoji: "🏋️"),
        ]),
        InterestCategory(name: "Essen & Trinken", interests: [
            Interest(id: "cooking", label: "Kochen", emoji: "🍳"),
            Interest(id: "baking", label: "Backen", emoji: "🥐"),
            Interest(id: "wine", label: "Wein", emoji: "🍷"),
            Interest(id: "coffee", label: "Kaffee", emoji: "☕️"),
            Interest(id: "cheese", label: "Käse", emoji: "🧀"),
            Interest(id: "vegan", label: "Vegan", emoji: "🌱"),
            Interest(id: "foodie", label: "Restaurants entdecken", emoji: "🍽️"),
        ]),
        InterestCategory(name: "Kultur & Medien", interests: [
            Interest(id: "reading", label: "Lesen", emoji: "📚"),
            Interest(id: "film", label: "Kino", emoji: "🎬"),
            Interest(id: "series", label: "Serien", emoji: "📺"),
            Interest(id: "museums", label: "Museen", emoji: "🏛️"),
            Interest(id: "history", label: "Geschichte", emoji: "📜"),
            Interest(id: "comics", label: "Comics & BD", emoji: "💭"),
            Interest(id: "podcasts", label: "Podcasts", emoji: "🎧"),
            Interest(id: "philosophy", label: "Philosophie", emoji: "🤔"),
        ]),
        InterestCategory(name: "Musik", interests: [
            Interest(id: "concerts", label: "Konzerte", emoji: "🎟️"),
            Interest(id: "guitar", label: "Gitarre", emoji: "🎸"),
            Interest(id: "piano", label: "Klavier", emoji: "🎹"),
            Interest(id: "chanson", label: "Chanson", emoji: "🎶"),
            Interest(id: "electronic", label: "Elektro", emoji: "🎛️"),
            Interest(id: "jazz", label: "Jazz", emoji: "🎷"),
            Interest(id: "hiphop", label: "Hip-Hop & Rap", emoji: "🎙️"),
        ]),
        InterestCategory(name: "Reisen & Leben", interests: [
            Interest(id: "travel", label: "Reisen", emoji: "✈️"),
            Interest(id: "roadtrips", label: "Roadtrips", emoji: "🚐"),
            Interest(id: "camping", label: "Camping", emoji: "🏕️"),
            Interest(id: "citytrips", label: "Städtereisen", emoji: "🏙️"),
            Interest(id: "nature", label: "Natur", emoji: "🌿"),
            Interest(id: "gardening", label: "Gärtnern", emoji: "🪴"),
            Interest(id: "animals", label: "Tiere", emoji: "🐾"),
        ]),
        InterestCategory(name: "Wissen & Spiel", interests: [
            Interest(id: "languages", label: "Sprachen", emoji: "🗣️"),
            Interest(id: "science", label: "Wissenschaft", emoji: "🔬"),
            Interest(id: "tech", label: "Technik", emoji: "💻"),
            Interest(id: "gaming", label: "Gaming", emoji: "🎮"),
            Interest(id: "boardgames", label: "Brettspiele", emoji: "🎲"),
            Interest(id: "chess", label: "Schach", emoji: "♟️"),
            Interest(id: "politics", label: "Politik & Gesellschaft", emoji: "🗳️"),
            Interest(id: "volunteering", label: "Ehrenamt", emoji: "🤲"),
            Interest(id: "sustainability", label: "Nachhaltigkeit", emoji: "♻️"),
        ]),
    ]

    static let all: [Interest] = categories.flatMap(\.interests)

    private static let byID: [String: Interest] = Dictionary(
        uniqueKeysWithValues: all.map { ($0.id, $0) }
    )

    static func interest(for key: String) -> Interest? { byID[key] }

    /// Anzeige auch für freie Hobbys älterer Profile.
    static func chipText(for key: String) -> String {
        interest(for: key)?.chipText ?? "✨ \(key)"
    }
}

// MARK: - Weitere Sprachen

struct OtherLanguage: Identifiable, Equatable {
    let id: String
    let label: String
    let flag: String

    var chipText: String { "\(flag) \(label)" }
}

enum OtherLanguageCatalog {
    static let all: [OtherLanguage] = [
        OtherLanguage(id: "en", label: "Englisch", flag: "🇬🇧"),
        OtherLanguage(id: "es", label: "Spanisch", flag: "🇪🇸"),
        OtherLanguage(id: "it", label: "Italienisch", flag: "🇮🇹"),
        OtherLanguage(id: "pt", label: "Portugiesisch", flag: "🇵🇹"),
        OtherLanguage(id: "nl", label: "Niederländisch", flag: "🇳🇱"),
        OtherLanguage(id: "pl", label: "Polnisch", flag: "🇵🇱"),
        OtherLanguage(id: "tr", label: "Türkisch", flag: "🇹🇷"),
        OtherLanguage(id: "ar", label: "Arabisch", flag: "🇸🇦"),
        OtherLanguage(id: "ru", label: "Russisch", flag: "🇷🇺"),
        OtherLanguage(id: "uk", label: "Ukrainisch", flag: "🇺🇦"),
        OtherLanguage(id: "zh", label: "Chinesisch", flag: "🇨🇳"),
        OtherLanguage(id: "ja", label: "Japanisch", flag: "🇯🇵"),
        OtherLanguage(id: "sv", label: "Schwedisch", flag: "🇸🇪"),
    ]

    static func language(for key: String) -> OtherLanguage? {
        all.first { $0.id == key }
    }
}

// MARK: - Profilstärke

/// Wie vollständig ein Profil ist — Bumble zeigt das als Prozentbalken mit
/// Tipps, was noch fehlt. Rein, damit es ohne View testbar ist.
enum ProfileStrength {
    struct Tip: Equatable {
        let text: String
        let points: Int
    }

    private struct Rule {
        let points: Int
        let tip: String
        let isMet: (ProfileDraft) -> Bool
    }

    private static let rules: [Rule] = [
        Rule(points: 15, tip: "Lade ein Foto hoch") { $0.photos.count >= 1 },
        Rule(points: 10, tip: "Füge ein zweites Foto hinzu") { $0.photos.count >= 2 },
        Rule(points: 10, tip: "Mit drei oder mehr Fotos wirkst du lebendiger") { $0.photos.count >= 3 },
        Rule(points: 15, tip: "Schreib ein paar Sätze über dich") {
            $0.bio.trimmingCharacters(in: .whitespacesAndNewlines).count >= 40
        },
        Rule(points: 10, tip: "Beantworte einen Prompt") { $0.details.prompts.count >= 1 },
        Rule(points: 5, tip: "Ein zweiter Prompt gibt Gesprächsstoff") { $0.details.prompts.count >= 2 },
        Rule(points: 10, tip: "Wähle mindestens drei Interessen") { $0.interests.count >= 3 },
        Rule(points: 5, tip: "Gib dein Sprachniveau an") { $0.details.learningLevel != nil },
        Rule(points: 5, tip: "Sag, was du suchst") { !$0.details.lookingFor.isEmpty },
        Rule(points: 5, tip: "Verrate deine Lernziele") { !$0.details.goals.isEmpty },
        Rule(points: 5, tip: "Wo wohnst du?") {
            !$0.details.city.trimmingCharacters(in: .whitespaces).isEmpty
        },
        Rule(points: 5, tip: "Ergänze deinen Geburtstag") { $0.details.birthDate != nil },
    ]

    /// 0…100.
    static func score(_ draft: ProfileDraft) -> Int {
        rules.filter { $0.isMet(draft) }.reduce(0) { $0 + $1.points }
    }

    /// Offene Punkte, die wertvollsten zuerst.
    static func tips(_ draft: ProfileDraft) -> [Tip] {
        rules
            .filter { !$0.isMet(draft) }
            .map { Tip(text: $0.tip, points: $0.points) }
            .sorted { $0.points > $1.points }
    }

    static func score(_ profile: CommunityProfile) -> Int {
        var draft = ProfileDraft(profile: profile)
        // Listen laden nur das Hauptfoto — gezählt wird, was es gibt.
        if profile.photoCount > draft.photos.count {
            draft.photos += Array(repeating: Data(), count: profile.photoCount - draft.photos.count)
        }
        return score(draft)
    }

    static func label(for score: Int) -> String {
        switch score {
        case ..<40: return "Ausbaufähig"
        case ..<70: return "Gut unterwegs"
        case ..<100: return "Stark"
        default: return "Perfekt"
        }
    }
}
