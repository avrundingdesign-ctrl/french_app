import Foundation

// MARK: - Filter

/// Filter fürs Entdecken — wie bei Bumble: Alter, Geschlecht, Niveau,
/// was jemand sucht. Lokal gespeichert, angewendet auf dem Gerät.
struct DiscoveryFilter: Codable, Equatable {
    static let ageRange: ClosedRange<Int> = ProfileLimits.minimumAge...80

    var minAge = DiscoveryFilter.ageRange.lowerBound
    var maxAge = DiscoveryFilter.ageRange.upperBound
    /// Profile ohne Altersangabe trotzdem zeigen?
    var includeWithoutAge = true
    /// Leer = alle.
    var genders: [Gender] = []
    /// Niveau der Gegenseite in *ihrer* Lernsprache (= meiner Muttersprache).
    var minLevel: LanguageLevel?
    var maxLevel: LanguageLevel?
    /// Mindestens eins davon muss passen; leer = egal.
    var lookingFor: [LookingFor] = []
    var onlyWithPhoto = false
    var onlySharedInterests = false

    static let standard = DiscoveryFilter()

    var isActive: Bool { self != .standard }

    /// Anzahl der gesetzten Filter — für das Badge am Filter-Knopf.
    var activeCount: Int {
        var count = 0
        if minAge != Self.ageRange.lowerBound || maxAge != Self.ageRange.upperBound || !includeWithoutAge { count += 1 }
        if !genders.isEmpty { count += 1 }
        if minLevel != nil || maxLevel != nil { count += 1 }
        if !lookingFor.isEmpty { count += 1 }
        if onlyWithPhoto { count += 1 }
        if onlySharedInterests { count += 1 }
        return count
    }

    // MARK: Speichern

    private static let storageKey = "community.discoveryFilter"

    static func load(defaults: UserDefaults = .standard) -> DiscoveryFilter {
        guard let data = defaults.data(forKey: storageKey),
              let filter = try? JSONDecoder().decode(DiscoveryFilter.self, from: data)
        else { return .standard }
        return filter
    }

    func save(defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }
}

// MARK: - Gemeinsamkeiten

struct Compatibility: Equatable {
    var sharedInterests: [String]
    var sharedGoals: [LearningGoal]
    var sharedLookingFor: [LookingFor]
    var sharedLanguages: [String]
    var sameCity: Bool

    var isEmpty: Bool {
        sharedInterests.isEmpty && sharedGoals.isEmpty && sharedLookingFor.isEmpty
            && sharedLanguages.isEmpty && !sameCity
    }

    /// Kurze Zusammenfassung für Karten („3 Gemeinsamkeiten").
    var count: Int {
        sharedInterests.count + sharedGoals.count + sharedLookingFor.count
            + sharedLanguages.count + (sameCity ? 1 : 0)
    }

    static func between(_ viewer: CommunityProfile, _ other: CommunityProfile) -> Compatibility {
        let viewerCity = viewer.details.city.trimmingCharacters(in: .whitespaces).lowercased()
        let otherCity = other.details.city.trimmingCharacters(in: .whitespaces).lowercased()
        return Compatibility(
            sharedInterests: other.interests.filter(viewer.interests.contains),
            sharedGoals: other.details.goals.filter(viewer.details.goals.contains),
            sharedLookingFor: other.details.lookingFor.filter(viewer.details.lookingFor.contains),
            sharedLanguages: other.details.otherLanguages.filter(viewer.details.otherLanguages.contains),
            sameCity: !viewerCity.isEmpty && viewerCity == otherCity
        )
    }
}

// MARK: - Stapel fürs Entdecken

enum DiscoveryRanking {
    static func passes(_ profile: CommunityProfile, filter: DiscoveryFilter, viewer: CommunityProfile) -> Bool {
        if let age = profile.age {
            guard age >= filter.minAge, age <= filter.maxAge else { return false }
        } else if !filter.includeWithoutAge {
            return false
        }
        if !filter.genders.isEmpty {
            guard let gender = profile.details.gender, filter.genders.contains(gender) else { return false }
        }
        if filter.minLevel != nil || filter.maxLevel != nil {
            guard let level = profile.details.learningLevel else { return false }
            if let minLevel = filter.minLevel, level < minLevel { return false }
            if let maxLevel = filter.maxLevel, level > maxLevel { return false }
        }
        if !filter.lookingFor.isEmpty {
            guard profile.details.lookingFor.contains(where: filter.lookingFor.contains) else { return false }
        }
        if filter.onlyWithPhoto && profile.photoCount == 0 { return false }
        if filter.onlySharedInterests && Compatibility.between(viewer, profile).sharedInterests.isEmpty {
            return false
        }
        return true
    }

    /// Punktzahl für die Reihenfolge: Gemeinsamkeiten, Aktivität, Vollständigkeit.
    static func score(_ profile: CommunityProfile, viewer: CommunityProfile, now: Date = .now) -> Double {
        let compatibility = Compatibility.between(viewer, profile)
        var score = Double(compatibility.sharedInterests.count) * 3
            + Double(compatibility.sharedGoals.count) * 2
            + Double(compatibility.sharedLookingFor.count) * 2
            + Double(compatibility.sharedLanguages.count)
            + (compatibility.sameCity ? 2 : 0)
        if let lastActive = profile.lastActiveAt {
            let hours = now.timeIntervalSince(lastActive) / 3600
            if hours < 24 { score += 3 } else if hours < 24 * 7 { score += 1.5 }
        }
        score += Double(ProfileStrength.score(profile)) / 25
        return score
    }

    static func deck(
        candidates: [CommunityProfile],
        viewer: CommunityProfile,
        filter: DiscoveryFilter,
        passed: Set<String>,
        now: Date = .now
    ) -> [CommunityProfile] {
        candidates
            .filter { !passed.contains($0.id) && $0.id != viewer.id }
            .filter { passes($0, filter: filter, viewer: viewer) }
            .map { ($0, score($0, viewer: viewer, now: now)) }
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                return lhs.0.createdAt > rhs.0.createdAt
            }
            .map(\.0)
    }
}

// MARK: - Übersprungene Profile

/// Profile, die beim Entdecken nach links gewischt wurden — rein lokal,
/// pro eigenem Profil. Die Gegenseite erfährt davon nichts.
struct PassedProfilesStore {
    private let key: String
    private let defaults: UserDefaults

    init(ownerID: String, defaults: UserDefaults = .standard) {
        key = "community.passed.\(ownerID)"
        self.defaults = defaults
    }

    var ids: Set<String> {
        Set(defaults.stringArray(forKey: key) ?? [])
    }

    func pass(_ id: String) {
        var list = defaults.stringArray(forKey: key) ?? []
        guard !list.contains(id) else { return }
        list.append(id)
        defaults.set(list, forKey: key)
    }

    func undo(_ id: String) {
        var list = defaults.stringArray(forKey: key) ?? []
        list.removeAll { $0 == id }
        defaults.set(list, forKey: key)
    }

    func reset() {
        defaults.removeObject(forKey: key)
    }
}

// MARK: - Aktivität

enum ActivityLabel {
    static func isOnline(_ lastActive: Date?, now: Date = .now) -> Bool {
        guard let lastActive else { return false }
        return now.timeIntervalSince(lastActive) < 15 * 60
    }

    static func text(_ lastActive: Date?, now: Date = .now, calendar: Calendar = .current) -> String? {
        guard let lastActive else { return nil }
        let interval = now.timeIntervalSince(lastActive)
        if interval < 15 * 60 { return "Gerade aktiv" }
        if calendar.isDate(lastActive, inSameDayAs: now) { return "Heute aktiv" }
        if interval < 3 * 86_400 { return "Kürzlich aktiv" }
        if interval < 14 * 86_400 { return "Diese Woche aktiv" }
        return nil
    }
}
