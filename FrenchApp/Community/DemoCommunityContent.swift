import UIKit

/// Demo-Profile für den Demo-Modus: ausgearbeitete Bumble-artige Profile mit
/// Fotos (im Code gezeichnet — Verlauf + Motiv, keine Bild-Assets).
enum DemoCommunityContent {
    /// Einmal pro Prozess erzeugt (Fotos zu zeichnen kostet ein paar ms).
    static let profiles: [CommunityProfile] = makeProfiles()

    private struct Seed {
        let id: String
        let name: String
        let age: Int
        let native: TandemLanguage
        let gender: Gender
        let pronouns: Pronouns?
        let city: String
        let hometown: String
        let job: String
        let workplace: String
        let school: String
        let education: EducationLevel?
        let level: LanguageLevel
        let bio: String
        let interests: [String]
        let lookingFor: [LookingFor]
        let goals: [LearningGoal]
        let correction: CorrectionStyle
        let times: [ChatTime]
        let styles: [ChatStyle]
        let languages: [String]
        let prompts: [(String, String)]
        let starSign: StarSign?
        let pets: Pets?
        let personality: Personality?
        let exercise: FitnessHabit?
        /// Aussehen des gezeichneten Porträts (Hauptfoto).
        let look: DemoPortrait.Look
        /// SF-Symbols für die weiteren „Fotos".
        let scenes: [String]
        let hue: CGFloat
        let activeHoursAgo: Double
        let joinedDaysAgo: Double
    }

    private static let seeds: [Seed] = [
        // MARK: Französische Muttersprachler (lernen Deutsch)
        Seed(
            id: "demo_camille", name: "Camille", age: 26, native: .french, gender: .woman, pronouns: .elle,
            city: "Lyon", hometown: "Annecy", job: "Ingenieurin für erneuerbare Energien", workplace: "Énergie Rhône",
            school: "INSA Lyon", education: .master, level: .b1,
            bio: "Salut ! Ingénieure le jour, cuisinière le soir. J'apprends l'allemand pour un poste à Munich — et parce que « Fernweh » est le plus beau mot du monde. Je cherche quelqu'un pour papoter deux ou trois fois par semaine 🙂",
            interests: ["cooking", "hiking", "film", "wine", "cheese"],
            lookingFor: [.tandem, .friendship], goals: [.career, .travel], correction: .always,
            times: [.evenings, .weekends], styles: [.text, .voice], languages: ["en", "it"],
            prompts: [
                ("favorite_word", "« Fernweh » — il n'existe même pas en français !"),
                ("perfect_sunday", "Marché de la Croix-Rousse, long brunch, puis un film allemand avec sous-titres."),
                ("city_tip", "Les traboules du Vieux-Lyon. Demande-moi le chemin 😉"),
            ],
            starSign: .leo, pets: .cat, personality: .ambivert, exercise: .sometimes,
            look: .init(skin: 0, hair: .brown, style: .long, shirt: 0.02), scenes: ["fork.knife", "mountain.2.fill"], hue: 0.02, activeHoursAgo: 0.1, joinedDaysAgo: 40
        ),
        Seed(
            id: "demo_theo", name: "Théo", age: 29, native: .french, gender: .man, pronouns: .il,
            city: "Toulouse", hometown: "Toulouse", job: "Musiker & Gitarrenlehrer", workplace: "",
            school: "Conservatoire de Toulouse", education: .bachelor, level: .a2,
            bio: "Musicien toulousain. J'ai un concert à Berlin l'été prochain et je veux pouvoir parler au public sans lire mes notes. On s'écrit ? Je réponds vite, promis.",
            interests: ["guitar", "concerts", "football", "jazz", "roadtrips"],
            lookingFor: [.tandem, .penpal], goals: [.travel, .culture], correction: .important,
            times: [.lunch, .spontaneous], styles: [.text, .voice], languages: ["es"],
            prompts: [
                ("funniest_mistake", "J'ai dit « Ich bin heiß » au lieu de « Mir ist heiß ». Silence total dans le bus."),
                ("why_learning", "Pour mon concert à Berlin — et pour comprendre enfin les paroles de Rammstein."),
            ],
            starSign: .sagittarius, pets: .dog, personality: .extrovert, exercise: .sometimes,
            look: .init(skin: 2, hair: .black, style: .curly, shirt: 0.6, beard: true), scenes: ["guitars.fill", "music.mic"], hue: 0.08, activeHoursAgo: 2, joinedDaysAgo: 18
        ),
        Seed(
            id: "demo_ines", name: "Inès", age: 31, native: .french, gender: .woman, pronouns: .elle,
            city: "Bordeaux", hometown: "Casablanca", job: "Yogalehrerin", workplace: "Studio Lumière",
            school: "", education: .bachelor, level: .b2,
            bio: "Prof de yoga à Bordeaux, grande lectrice, toujours un livre dans le sac. L'allemand me fascine depuis que j'ai lu Hesse en traduction — maintenant je veux l'original.",
            interests: ["yoga", "reading", "travel", "vegan", "nature"],
            lookingFor: [.tandem, .culture], goals: [.culture, .fun], correction: .always,
            times: [.mornings, .weekends], styles: [.text, .video], languages: ["ar", "en", "es"],
            prompts: [
                ("recommend", "« Siddhartha » de Hermann Hesse. Et toi, quel livre m'offrirais-tu ?"),
                ("simple_pleasure", "Le premier café sur le balcon, quand la ville dort encore."),
            ],
            starSign: .pisces, pets: .noPets, personality: .introvert, exercise: .active,
            look: .init(skin: 3, hair: .black, style: .bun, shirt: 0.8), scenes: ["book.fill", "leaf.fill"], hue: 0.78, activeHoursAgo: 20, joinedDaysAgo: 9
        ),
        Seed(
            id: "demo_margaux", name: "Margaux", age: 23, native: .french, gender: .woman, pronouns: .elle,
            city: "Paris", hometown: "Rennes", job: "Jurastudentin", workplace: "",
            school: "Sorbonne", education: .studying, level: .b1,
            bio: "Étudiante en droit, je pars en Erasmus à Heidelberg en septembre ! Je cherche quelqu'un pour m'aider avec l'allemand du quotidien — et pour me dire où on mange les meilleurs Brezeln.",
            interests: ["museums", "series", "coffee", "dancing", "politics"],
            lookingFor: [.friendship, .tandem], goals: [.studies, .moving], correction: .always,
            times: [.evenings], styles: [.text, .video, .inPerson], languages: ["en"],
            prompts: [
                ("help_me", "Der, die, das… pourquoi « das Mädchen » est neutre ?!"),
                ("talk_about", "Les séries allemandes. J'ai fini « Dark » deux fois."),
                ("first_message", "Ta recommandation de série + une raison de la regarder."),
            ],
            starSign: .gemini, pets: .wantOne, personality: .extrovert, exercise: .rarely,
            look: .init(skin: 0, hair: .red, style: .long, shirt: 0.95, glasses: true), scenes: ["building.columns.fill", "cup.and.saucer.fill"], hue: 0.92, activeHoursAgo: 0.05, joinedDaysAgo: 3
        ),
        Seed(
            id: "demo_lucas", name: "Lucas", age: 34, native: .french, gender: .man, pronouns: .il,
            city: "Marseille", hometown: "Marseille", job: "Softwareentwickler", workplace: "Calanque Labs",
            school: "", education: .master, level: .a2,
            bio: "Dev le jour, surfeur quand il y a du mistral. Mon équipe est à Berlin, donc… il est temps d'apprendre l'allemand pour de vrai. Fan de jeux de société, je te bats au Catan.",
            interests: ["tech", "surfing", "gaming", "sailing", "boardgames"],
            lookingFor: [.tandem], goals: [.career], correction: .important,
            times: [.lunch, .evenings], styles: [.text, .video], languages: ["en"],
            prompts: [
                ("unpopular_opinion", "La pizza à l'ananas est délicieuse. Voilà, c'est dit."),
                ("good_partner", "Je suis patient, je corrige gentiment et j'envoie des mèmes."),
            ],
            starSign: .capricorn, pets: .noPets, personality: .ambivert, exercise: .active,
            look: .init(skin: 1, hair: .darkBrown, style: .short, shirt: 0.55), scenes: ["laptopcomputer", "sailboat.fill"], hue: 0.55, activeHoursAgo: 30, joinedDaysAgo: 60
        ),
        Seed(
            id: "demo_chloe", name: "Chloé", age: 27, native: .french, gender: .woman, pronouns: .elle,
            city: "Strasbourg", hometown: "Colmar", job: "Krankenpflegerin", workplace: "Hôpital Civil",
            school: "", education: .bachelor, level: .b2,
            bio: "Infirmière à Strasbourg — l'Allemagne est à dix minutes à vélo ! Je parle déjà pas mal, mais je veux devenir vraiment à l'aise. J'adore la pâtisserie et mon jardin partagé.",
            interests: ["cycling", "baking", "gardening", "animals", "podcasts"],
            lookingFor: [.tandem, .friendship], goals: [.career, .moving], correction: .always,
            times: [.mornings, .weekends], styles: [.text, .voice, .inPerson], languages: ["en"],
            prompts: [
                ("comfort_food", "Une tarte flambée, évidemment. Ou un Kaiserschmarrn."),
                ("teach_you", "La différence entre une bonne et une excellente madeleine."),
            ],
            starSign: .virgo, pets: .both, personality: .ambivert, exercise: .active,
            look: .init(skin: 0, hair: .blond, style: .bun, shirt: 0.35), scenes: ["bicycle", "birthday.cake.fill"], hue: 0.33, activeHoursAgo: 5, joinedDaysAgo: 25
        ),
        Seed(
            id: "demo_hugo", name: "Hugo", age: 22, native: .french, gender: .man, pronouns: .il,
            city: "Nantes", hometown: "Nantes", job: "Filmstudent", workplace: "",
            school: "École de cinéma de Nantes", education: .studying, level: .a1,
            bio: "Étudiant en cinéma, je débute en allemand (sois indulgent·e !). Je rêve de faire un court-métrage à Berlin. Photographe argentique à mes heures.",
            interests: ["film", "photography", "comics", "hiphop", "citytrips"],
            lookingFor: [.tandem, .culture], goals: [.culture, .fun], correction: .onRequest,
            times: [.spontaneous, .evenings], styles: [.text], languages: ["en"],
            prompts: [
                ("dream_sentence", "« Und… Action! » sur un plateau à Berlin."),
                ("ask_me", "Mon top 3 des films de Wim Wenders."),
            ],
            starSign: .aquarius, pets: nil, personality: .introvert, exercise: .rarely,
            look: .init(skin: 1, hair: .brown, style: .curly, shirt: 0.7, glasses: true), scenes: ["film.fill", "camera.fill"], hue: 0.65, activeHoursAgo: 50, joinedDaysAgo: 6
        ),
        Seed(
            id: "demo_lea", name: "Léa", age: 38, native: .french, gender: .woman, pronouns: .elle,
            city: "Montpellier", hometown: "Genève", job: "Architektin", workplace: "Atelier Garrigue",
            school: "", education: .master, level: .c1,
            bio: "Architecte, grimpeuse, amatrice de vins du Sud. Mon allemand est bon mais rouillé — je cherche des conversations de fond : design, villes, société.",
            interests: ["design", "art", "wine", "climbing", "travel"],
            lookingFor: [.tandem, .culture], goals: [.culture, .career], correction: .important,
            times: [.evenings, .weekends], styles: [.video, .text], languages: ["en", "it"],
            prompts: [
                ("debate", "Est-ce que les villes devraient bannir les voitures ? (Spoiler : oui.)"),
                ("next_trip", "Le Bauhaus à Dessau, enfin."),
            ],
            starSign: .libra, pets: .noPets, personality: .ambivert, exercise: .active,
            look: .init(skin: 2, hair: .darkBrown, style: .short, shirt: 0.12, glasses: true), scenes: ["pencil.and.ruler.fill", "figure.climbing"], hue: 0.12, activeHoursAgo: 12, joinedDaysAgo: 80
        ),

        // MARK: Deutsche Muttersprachler (lernen Französisch)
        Seed(
            id: "demo_lena", name: "Lena", age: 28, native: .german, gender: .woman, pronouns: .sieIhr,
            city: "Hamburg", hometown: "Kiel", job: "UX-Designerin", workplace: "Hafenstudio",
            school: "HAW Hamburg", education: .bachelor, level: .b1,
            bio: "Hallo! Designerin aus Hamburg, verliebt in die bretonische Küste. Ich will endlich mit den Leuten im Crêpe-Laden mehr reden als „Une crêpe, s'il vous plaît“.",
            interests: ["sailing", "photography", "design", "coffee", "citytrips"],
            lookingFor: [.tandem, .friendship], goals: [.travel, .fun], correction: .always,
            times: [.evenings, .weekends], styles: [.text, .voice], languages: ["en", "sv"],
            prompts: [
                ("next_trip", "Mit dem Segelboot nach Saint-Malo — irgendwann."),
                ("green_flag", "Wer über die eigenen Sprachfehler lachen kann."),
            ],
            starSign: .cancer, pets: .noPets, personality: .ambivert, exercise: .sometimes,
            look: .init(skin: 0, hair: .blond, style: .long, shirt: 0.58), scenes: ["sailboat.fill", "camera.fill"], hue: 0.58, activeHoursAgo: 0.2, joinedDaysAgo: 30
        ),
        Seed(
            id: "demo_moritz", name: "Moritz", age: 32, native: .german, gender: .man, pronouns: .erIhm,
            city: "München", hometown: "Rosenheim", job: "Koch", workplace: "Wirtshaus am Markt",
            school: "", education: .apprenticeship, level: .a2,
            bio: "Koch in München. Ich will für ein Jahr in ein Restaurant nach Lyon — dafür brauche ich mehr als Küchenfranzösisch. Tausche bayerische Rezepte gegen französische Grammatik.",
            interests: ["cooking", "wine", "cheese", "skiing", "football"],
            lookingFor: [.tandem, .friendship], goals: [.career, .moving], correction: .always,
            times: [.mornings, .lunch], styles: [.text, .voice], languages: ["it"],
            prompts: [
                ("teach_you", "Wie man einen Kaiserschmarrn macht, der nicht zerfällt."),
                ("why_learning", "Ein Jahr in Lyon kochen. Großer Traum."),
            ],
            starSign: .taurus, pets: .dog, personality: .extrovert, exercise: .active,
            look: .init(skin: 0, hair: .brown, style: .short, shirt: 0.03, beard: true), scenes: ["frying.pan.fill", "figure.skiing.downhill"], hue: 0.03, activeHoursAgo: 3, joinedDaysAgo: 14
        ),
        Seed(
            id: "demo_sophie", name: "Sophie", age: 25, native: .german, gender: .woman, pronouns: .sieIhr,
            city: "Berlin", hometown: "Leipzig", job: "Medizinstudentin", workplace: "",
            school: "Charité", education: .studying, level: .b2,
            bio: "Medizinstudium in Berlin, Famulatur in Paris im Frühjahr. Laufe jeden Morgen an der Spree und höre dabei französische Podcasts — jetzt brauche ich echte Gespräche!",
            interests: ["running", "reading", "concerts", "electronic", "volunteering"],
            lookingFor: [.tandem], goals: [.studies, .career], correction: .always,
            times: [.mornings, .evenings], styles: [.text, .video], languages: ["en", "es"],
            prompts: [
                ("proud_of", "Mein erster Halbmarathon — in 1:58!"),
                ("talk_about", "Französischer Rap. Ich verstehe noch nur jedes dritte Wort."),
            ],
            starSign: .aries, pets: .noPets, personality: .extrovert, exercise: .active,
            look: .init(skin: 1, hair: .black, style: .long, shirt: 0.85), scenes: ["figure.run", "headphones"], hue: 0.85, activeHoursAgo: 1, joinedDaysAgo: 4
        ),
        Seed(
            id: "demo_felix", name: "Felix", age: 41, native: .german, gender: .man, pronouns: .erIhm,
            city: "Köln", hometown: "Bonn", job: "Geschichtslehrer", workplace: "Gymnasium",
            school: "Uni Köln", education: .master, level: .b1,
            bio: "Geschichtslehrer, Schachspieler, Jazzhörer. Ich plane mit meiner Klasse einen Austausch nach Lille und will dort nicht nur Zeigefinger-Französisch sprechen.",
            interests: ["history", "chess", "cycling", "jazz", "museums"],
            lookingFor: [.tandem, .penpal], goals: [.career, .culture], correction: .important,
            times: [.evenings], styles: [.text], languages: ["en", "nl"],
            prompts: [
                ("ask_me", "Warum die Französische Revolution eigentlich in einer Bäckerei begann."),
                ("two_truths", "Ich habe gegen einen Großmeister remis gespielt. Ich kann jonglieren. Ich mag keinen Käse."),
            ],
            starSign: .scorpio, pets: .cat, personality: .introvert, exercise: .sometimes,
            look: .init(skin: 0, hair: .gray, style: .short, shirt: 0.45, glasses: true, beard: true), scenes: ["checkerboard.rectangle", "music.note"], hue: 0.45, activeHoursAgo: 26, joinedDaysAgo: 55
        ),
        Seed(
            id: "demo_mia", name: "Mia", age: 21, native: .german, gender: .woman, pronouns: .sieIhr,
            city: "Freiburg", hometown: "Freiburg", job: "Studentin Umweltwissenschaften", workplace: "",
            school: "Uni Freiburg", education: .studying, level: .a2,
            bio: "Studiere Umweltwissenschaften in Freiburg — Frankreich ist quasi nebenan, aber mein Französisch ist noch auf Schulniveau. Gerne auch mal ein Treffen am Rhein!",
            interests: ["sustainability", "hiking", "vegan", "guitar", "camping"],
            lookingFor: [.tandem, .friendship], goals: [.studies, .fun], correction: .always,
            times: [.weekends, .spontaneous], styles: [.text, .inPerson], languages: ["en"],
            prompts: [
                ("perfect_sunday", "Fahrrad nach Colmar, Flammkuchen, zurück mit dem Zug."),
                ("make_me_laugh", "Französische Wortspiele erklären. Ich verstehe sie nie beim ersten Mal."),
            ],
            starSign: .sagittarius, pets: .wantOne, personality: .extrovert, exercise: .active,
            look: .init(skin: 4, hair: .black, style: .curly, shirt: 0.3), scenes: ["tent.fill", "leaf.fill"], hue: 0.30, activeHoursAgo: 8, joinedDaysAgo: 2
        ),
    ]

    private static func makeProfiles() -> [CommunityProfile] {
        let now = Date.now
        let calendar = Calendar.current
        return seeds.map { seed in
            var details = ProfileDetails()
            details.birthDate = calendar.date(byAdding: .day, value: -(seed.age * 365 + 120), to: now)
            details.gender = seed.gender
            details.pronouns = seed.pronouns
            details.city = seed.city
            details.hometown = seed.hometown
            details.jobTitle = seed.job
            details.workplace = seed.workplace
            details.school = seed.school
            details.educationLevel = seed.education
            details.learningLevel = seed.level
            details.lookingFor = seed.lookingFor
            details.goals = seed.goals
            details.correction = seed.correction
            details.availability = seed.times
            details.chatStyles = seed.styles
            details.otherLanguages = seed.languages
            details.prompts = seed.prompts.map { ProfilePrompt(id: $0.0, answer: $0.1) }
            details.starSign = seed.starSign
            details.pets = seed.pets
            details.personality = seed.personality
            details.exercise = seed.exercise

            let photos = [DemoPhotoRenderer.portrait(seed.look, hue: seed.hue)]
                + seed.scenes.enumerated().map { index, symbol in
                    DemoPhotoRenderer.scene(symbol: symbol, hue: seed.hue, variant: index + 1)
                }
            return CommunityProfile(
                id: seed.id,
                displayName: seed.name,
                bio: seed.bio,
                interests: seed.interests,
                nativeLanguage: seed.native,
                createdAt: now.addingTimeInterval(-seed.joinedDaysAgo * 86_400),
                photos: photos,
                lastActiveAt: now.addingTimeInterval(-seed.activeHoursAgo * 3600),
                details: details
            )
        }
    }

    /// Eigenes Beispielprofil für den Showcase-Start (`--community-showcase`).
    static func showcaseDraft(native: TandemLanguage) -> ProfileDraft {
        var draft = ProfileDraft()
        draft.displayName = native == .german ? "Alex" : "Alexis"
        draft.nativeLanguage = native
        draft.bio = native == .german
            ? "Hallo! Ich bin Alex aus Köln, arbeite im Marketing und lerne Französisch, weil ich jedes Jahr in die Provence fahre. Ich koche gern und suche Leute zum Quatschen über Essen, Filme und Reisen."
            : "Salut ! Alexis, de Lyon. J'apprends l'allemand pour le travail et parce que j'adore Berlin."
        draft.interests = ["cooking", "film", "travel", "wine", "hiking"]
        draft.details.birthDate = Calendar.current.date(byAdding: .year, value: -30, to: .now)
        draft.details.city = native == .german ? "Köln" : "Lyon"
        draft.details.hometown = native == .german ? "Aachen" : "Grenoble"
        draft.details.jobTitle = "Marketing"
        draft.details.learningLevel = .a2
        draft.details.lookingFor = [.tandem, .friendship]
        draft.details.goals = [.travel, .fun]
        draft.details.correction = .always
        draft.details.availability = [.evenings, .weekends]
        draft.details.chatStyles = [.text, .voice]
        draft.details.otherLanguages = ["en"]
        draft.details.prompts = [
            ProfilePrompt(id: "why_learning", answer: "Jeden Sommer Provence — und ich will mehr sagen können als „Un café, s'il vous plaît“."),
            ProfilePrompt(id: "comfort_food", answer: "Ratatouille nach dem Rezept meiner Gastmutter."),
        ]
        draft.details.personality = .ambivert
        draft.photos = [
            DemoPhotoRenderer.portrait(.init(skin: 1, hair: .darkBrown, style: .short, shirt: 0.6), hue: 0.6),
            DemoPhotoRenderer.scene(symbol: "fork.knife", hue: 0.6, variant: 1),
            DemoPhotoRenderer.scene(symbol: "sun.max.fill", hue: 0.6, variant: 2),
        ]
        return draft
    }
}

/// Zeichnet „Fotos" für Demo-Profile: weicher Farbverlauf mit Lichtkreisen,
/// darauf ein illustriertes Porträt oder ein Motiv (SF Symbol).
/// Bewusst ohne Emoji — die fehlen in manchen Simulator-Runtimes.
/// Deterministisch: gleiche Eingabe, gleiches Bild.
enum DemoPhotoRenderer {
    static let size = CGSize(width: 600, height: 750)

    static func portrait(_ look: DemoPortrait.Look, hue: CGFloat) -> Data {
        render(hue: hue, variant: 0, seed: look.seed) { context in
            DemoPortrait.draw(look, in: context, size: size)
        }
    }

    static func scene(symbol: String, hue: CGFloat, variant: Int) -> Data {
        render(hue: hue, variant: variant, seed: symbol.hashValueStable) { _ in
            // Bodenschatten
            UIColor.black.withAlphaComponent(0.12).setFill()
            UIBezierPath(ovalIn: CGRect(x: 130, y: 590, width: 340, height: 60)).fill()
            let configuration = UIImage.SymbolConfiguration(pointSize: 250, weight: .semibold)
            guard let image = UIImage(systemName: symbol, withConfiguration: configuration)?
                .withTintColor(.white, renderingMode: .alwaysOriginal)
            else { return }
            let fit = min(380 / image.size.width, 380 / image.size.height, 1.4)
            let drawSize = CGSize(width: image.size.width * fit, height: image.size.height * fit)
            let origin = CGPoint(x: (size.width - drawSize.width) / 2, y: 600 - drawSize.height)
            image.draw(in: CGRect(origin: origin, size: drawSize))
        }
    }

    private static func render(hue: CGFloat, variant: Int, seed: Int, content: (CGContext) -> Void) -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let image = renderer.image { context in
            let cg = context.cgContext
            let shift = CGFloat(variant) * 0.07
            let top = UIColor(hue: (hue + shift).truncatingRemainder(dividingBy: 1), saturation: 0.5, brightness: 0.98, alpha: 1)
            let bottom = UIColor(hue: (hue + shift + 0.12).truncatingRemainder(dividingBy: 1), saturation: 0.72, brightness: 0.74, alpha: 1)
            if let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [top.cgColor, bottom.cgColor] as CFArray,
                locations: [0, 1]
            ) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width * 0.3, y: size.height), options: [])
            }
            var generator = SeededGenerator(seed: UInt64(bitPattern: Int64(seed &+ variant &* 31)))
            for _ in 0..<7 {
                let radius = CGFloat.random(in: 40...150, using: &generator)
                let x = CGFloat.random(in: 0...size.width, using: &generator)
                let y = CGFloat.random(in: 0...size.height, using: &generator)
                UIColor.white.withAlphaComponent(CGFloat.random(in: 0.06...0.18, using: &generator)).setFill()
                UIBezierPath(ovalIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)).fill()
            }
            content(cg)
        }
        return image.jpegData(compressionQuality: 0.82) ?? Data()
    }
}

/// Flaches, illustriertes Porträt im Comic-Stil der App.
enum DemoPortrait {
    enum Hair {
        case black, darkBrown, brown, blond, red, gray

        var color: UIColor {
            switch self {
            case .black: return UIColor(red: 0.13, green: 0.11, blue: 0.12, alpha: 1)
            case .darkBrown: return UIColor(red: 0.27, green: 0.17, blue: 0.11, alpha: 1)
            case .brown: return UIColor(red: 0.47, green: 0.30, blue: 0.17, alpha: 1)
            case .blond: return UIColor(red: 0.93, green: 0.76, blue: 0.42, alpha: 1)
            case .red: return UIColor(red: 0.76, green: 0.33, blue: 0.16, alpha: 1)
            case .gray: return UIColor(red: 0.66, green: 0.66, blue: 0.68, alpha: 1)
            }
        }
    }

    enum Style { case short, long, bun, curly }

    struct Look {
        /// 0 (hell) … 4 (dunkel)
        var skin: Int
        var hair: Hair
        var style: Style
        /// Farbton des Oberteils (0…1).
        var shirt: CGFloat
        var glasses = false
        var beard = false

        var seed: Int { skin * 7 + Int(shirt * 100) * 13 + (glasses ? 3 : 0) + (beard ? 5 : 0) }
    }

    private static let skins: [UIColor] = [
        UIColor(red: 0.99, green: 0.86, blue: 0.75, alpha: 1),
        UIColor(red: 0.95, green: 0.77, blue: 0.62, alpha: 1),
        UIColor(red: 0.84, green: 0.62, blue: 0.45, alpha: 1),
        UIColor(red: 0.65, green: 0.45, blue: 0.31, alpha: 1),
        UIColor(red: 0.45, green: 0.30, blue: 0.21, alpha: 1),
    ]

    static func draw(_ look: Look, in cg: CGContext, size: CGSize) {
        let skin = skins[max(0, min(skins.count - 1, look.skin))]
        let shade = skin.shaded(0.86)
        let ink = UIColor(red: 0.13, green: 0.15, blue: 0.26, alpha: 1)
        let hair = look.hair.color
        let cx = size.width / 2
        let headRect = CGRect(x: cx - 120, y: 250, width: 240, height: 280)

        // Lange Haare hinter dem Kopf
        if look.style == .long {
            hair.setFill()
            UIBezierPath(roundedRect: CGRect(x: cx - 150, y: 230, width: 300, height: 400), cornerRadius: 140).fill()
        }

        // Oberkörper
        let shirt = UIColor(hue: look.shirt, saturation: 0.55, brightness: 0.85, alpha: 1)
        shirt.setFill()
        UIBezierPath(roundedRect: CGRect(x: cx - 210, y: 590, width: 420, height: 260), cornerRadius: 150).fill()
        // Hals
        shade.setFill()
        UIBezierPath(roundedRect: CGRect(x: cx - 42, y: 480, width: 84, height: 140), cornerRadius: 30).fill()
        // Kragen
        shirt.shaded(0.85).setFill()
        let collar = UIBezierPath()
        collar.move(to: CGPoint(x: cx - 70, y: 600))
        collar.addQuadCurve(to: CGPoint(x: cx + 70, y: 600), controlPoint: CGPoint(x: cx, y: 670))
        collar.addLine(to: CGPoint(x: cx + 90, y: 610))
        collar.addQuadCurve(to: CGPoint(x: cx - 90, y: 610), controlPoint: CGPoint(x: cx, y: 700))
        collar.close()
        collar.fill()

        // Ohren
        skin.setFill()
        UIBezierPath(ovalIn: CGRect(x: headRect.minX - 22, y: 380, width: 50, height: 70)).fill()
        UIBezierPath(ovalIn: CGRect(x: headRect.maxX - 28, y: 380, width: 50, height: 70)).fill()
        // Kopf
        UIBezierPath(ovalIn: headRect).fill()

        // Bart
        if look.beard {
            // Sichel entlang des Kinns, unterhalb des Mundes.
            hair.withAlphaComponent(0.85).setFill()
            let beard = UIBezierPath()
            beard.move(to: CGPoint(x: headRect.minX + 14, y: 430))
            beard.addQuadCurve(to: CGPoint(x: headRect.maxX - 14, y: 430), controlPoint: CGPoint(x: cx, y: 640))
            beard.addQuadCurve(to: CGPoint(x: headRect.minX + 14, y: 430), controlPoint: CGPoint(x: cx, y: 545))
            beard.fill()
        }

        // Haare oben
        hair.setFill()
        switch look.style {
        case .short:
            let cap = UIBezierPath()
            cap.move(to: CGPoint(x: headRect.minX - 4, y: 380))
            cap.addQuadCurve(to: CGPoint(x: headRect.maxX + 4, y: 380), controlPoint: CGPoint(x: cx, y: 150))
            cap.addQuadCurve(to: CGPoint(x: headRect.minX - 4, y: 380), controlPoint: CGPoint(x: cx + 40, y: 290))
            cap.fill()
        case .long:
            let cap = UIBezierPath()
            cap.move(to: CGPoint(x: headRect.minX - 10, y: 430))
            cap.addQuadCurve(to: CGPoint(x: headRect.maxX + 10, y: 430), controlPoint: CGPoint(x: cx, y: 120))
            cap.addQuadCurve(to: CGPoint(x: cx - 10, y: 300), controlPoint: CGPoint(x: headRect.maxX - 10, y: 300))
            cap.addQuadCurve(to: CGPoint(x: headRect.minX - 10, y: 430), controlPoint: CGPoint(x: headRect.minX + 20, y: 310))
            cap.fill()
        case .bun:
            UIBezierPath(ovalIn: CGRect(x: cx - 60, y: 175, width: 120, height: 110)).fill()
            let cap = UIBezierPath()
            cap.move(to: CGPoint(x: headRect.minX + 2, y: 370))
            cap.addQuadCurve(to: CGPoint(x: headRect.maxX - 2, y: 370), controlPoint: CGPoint(x: cx, y: 170))
            cap.addQuadCurve(to: CGPoint(x: headRect.minX + 2, y: 370), controlPoint: CGPoint(x: cx, y: 300))
            cap.fill()
        case .curly:
            for index in 0..<9 {
                let angle = CGFloat.pi * (1.05 + CGFloat(index) * 0.112)
                let x = cx + cos(angle) * 125
                let y = 360 + sin(angle) * 130
                UIBezierPath(ovalIn: CGRect(x: x - 52, y: y - 52, width: 104, height: 104)).fill()
            }
        }

        // Gesicht
        ink.setFill()
        UIBezierPath(ovalIn: CGRect(x: cx - 58, y: 395, width: 22, height: 26)).fill()
        UIBezierPath(ovalIn: CGRect(x: cx + 36, y: 395, width: 22, height: 26)).fill()
        UIColor.white.setFill()
        UIBezierPath(ovalIn: CGRect(x: cx - 52, y: 399, width: 7, height: 7)).fill()
        UIBezierPath(ovalIn: CGRect(x: cx + 42, y: 399, width: 7, height: 7)).fill()

        UIColor(red: 0.98, green: 0.45, blue: 0.45, alpha: 0.35).setFill()
        UIBezierPath(ovalIn: CGRect(x: cx - 98, y: 440, width: 44, height: 26)).fill()
        UIBezierPath(ovalIn: CGRect(x: cx + 54, y: 440, width: 44, height: 26)).fill()

        let smile = UIBezierPath()
        smile.move(to: CGPoint(x: cx - 34, y: 462))
        smile.addQuadCurve(to: CGPoint(x: cx + 34, y: 462), controlPoint: CGPoint(x: cx, y: 498))
        smile.lineWidth = 7
        smile.lineCapStyle = .round
        ink.setStroke()
        smile.stroke()

        if look.glasses {
            let left = UIBezierPath(roundedRect: CGRect(x: cx - 88, y: 380, width: 72, height: 58), cornerRadius: 20)
            let right = UIBezierPath(roundedRect: CGRect(x: cx + 16, y: 380, width: 72, height: 58), cornerRadius: 20)
            let bridge = UIBezierPath()
            bridge.move(to: CGPoint(x: cx - 16, y: 404))
            bridge.addQuadCurve(to: CGPoint(x: cx + 16, y: 404), controlPoint: CGPoint(x: cx, y: 394))
            for path in [left, right, bridge] {
                path.lineWidth = 7
                path.stroke()
            }
        }
        _ = cg
    }
}

private extension UIColor {
    func shaded(_ factor: CGFloat) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return self }
        return UIColor(hue: h, saturation: s, brightness: b * factor, alpha: a)
    }
}

private extension String {
    /// Stabiler Hash (Swifts `hashValue` ist pro Prozess zufällig gesalzen).
    var hashValueStable: Int {
        var hash = 5381
        for scalar in unicodeScalars {
            hash = (hash &* 33) &+ Int(scalar.value)
        }
        return hash
    }
}
