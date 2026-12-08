import Foundation
import ImageIO
import UniformTypeIdentifiers

// MARK: - Dauerhaftes Chat-Archiv

/// Ein Gespräch mit einer Person, wie es auf dem Gerät liegt.
struct ArchivedConversation: Codable, Equatable {
    var match: TandemMatch
    /// Schnappschuss des Partners (Hauptfoto als Vorschaubild) — damit Name
    /// und Gesicht auch offline und ohne Server-Roundtrip da sind.
    var partner: CommunityProfile?
    var messages: [ChatMessage]
}

/// Lokales Archiv aller Tandem-Chats, eine JSON-Datei pro eigenem Profil
/// in Application Support.
///
/// Warum zusätzlich zu CloudKit: Chats öffnen sofort (auch offline), der
/// Verlauf ist nicht durch Abfragelimits gedeckelt, nach neuen Nachrichten
/// wird nur noch ab der letzten bekannten gefragt, und die Suche läuft über
/// alle Gespräche. Beendete Tandems verschwinden auch hier.
actor ChatArchive {
    private let url: URL
    private var cache: [String: ArchivedConversation]?

    init(ownerID: String, directory: URL? = nil) {
        let manager = FileManager.default
        let base = directory ?? (try? manager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? manager.temporaryDirectory
        let safeOwner = ownerID.replacingOccurrences(
            of: "[^A-Za-z0-9_-]", with: "_", options: .regularExpression
        )
        url = base.appendingPathComponent("tandem-archive-\(safeOwner).json")
    }

    private func load() -> [String: ArchivedConversation] {
        if let cache { return cache }
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: ArchivedConversation].self, from: data)
        else {
            cache = [:]
            return [:]
        }
        cache = decoded
        return decoded
    }

    private func persist(_ conversations: [String: ArchivedConversation]) {
        cache = conversations
        if let data = try? JSONEncoder().encode(conversations) {
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    // MARK: Lesen

    func conversations() -> [ArchivedConversation] {
        load().values.sorted { Self.activity($0) > Self.activity($1) }
    }

    private static func activity(_ conversation: ArchivedConversation) -> Date {
        conversation.messages.last?.sentAt ?? conversation.match.relationshipDate
    }

    func conversation(matchID: String) -> ArchivedConversation? {
        load()[matchID]
    }

    func messages(matchID: String) -> [ChatMessage] {
        load()[matchID]?.messages ?? []
    }

    /// Volltextsuche über alle Gespräche (Groß-/Kleinschreibung und Akzente egal).
    func search(_ query: String) -> [(match: TandemMatch, message: ChatMessage)] {
        let needle = query.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return [] }
        var hits: [(TandemMatch, ChatMessage)] = []
        for conversation in load().values {
            for message in conversation.messages
            where message.text.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                hits.append((conversation.match, message))
            }
        }
        return hits.sorted { $0.1.sentAt > $1.1.sentAt }
    }

    // MARK: Schreiben

    /// Neue Nachrichten einsortieren; liefert den vollständigen Verlauf.
    @discardableResult
    func merge(_ incoming: [ChatMessage], match: TandemMatch, partner: CommunityProfile?) -> [ChatMessage] {
        var all = load()
        let existing = all[match.id]
        var conversation = existing ?? ArchivedConversation(match: match, partner: nil, messages: [])
        conversation.match = match
        if let partner, Self.needsSnapshot(conversation.partner, for: partner) {
            conversation.partner = Self.snapshot(of: partner)
        }
        conversation.messages = ChatMerge.merge(conversation.messages, incoming)
        // Nur schreiben, wenn sich wirklich etwas geändert hat — der offene
        // Chat gleicht alle paar Sekunden ab.
        if conversation != existing {
            all[match.id] = conversation
            persist(all)
        }
        return conversation.messages
    }

    /// Tandems, Partner und Freundschaftsstand abgleichen; beendete Tandems
    /// fliegen raus.
    func sync(matches: [TandemMatch], partners: [String: CommunityProfile], viewerID: String) {
        let before = load()
        var all = before
        let active = matches.filter { $0.status == .accepted }
        let activeIDs = Set(active.map(\.id))
        for id in all.keys where !activeIDs.contains(id) {
            all[id] = nil
        }
        for match in active {
            var conversation = all[match.id] ?? ArchivedConversation(match: match, partner: nil, messages: [])
            conversation.match = match
            if let partner = partners[match.otherProfileID(for: viewerID)],
               Self.needsSnapshot(conversation.partner, for: partner) {
                conversation.partner = Self.snapshot(of: partner)
            }
            all[match.id] = conversation
        }
        if all != before { persist(all) }
    }

    /// Vorschaubild neu rechnen nur, wenn sich am Profil etwas geändert hat.
    private static func needsSnapshot(_ existing: CommunityProfile?, for profile: CommunityProfile) -> Bool {
        guard let existing else { return true }
        return existing.displayName != profile.displayName
            || existing.details != profile.details
            || existing.bio != profile.bio
            || existing.interests != profile.interests
            || existing.photoCount != profile.photoCount
            || existing.lastActiveAt != profile.lastActiveAt
            || (existing.photos.isEmpty != (profile.photoData == nil))
    }

    func remove(matchID: String) {
        var all = load()
        all[matchID] = nil
        persist(all)
    }

    func wipe() {
        cache = [:]
        try? FileManager.default.removeItem(at: url)
    }

    /// Schnappschuss ohne Galerie, Hauptfoto als kleines Vorschaubild.
    private static func snapshot(of profile: CommunityProfile) -> CommunityProfile {
        var copy = profile
        copy.photos = profile.photoData
            .flatMap { PhotoProcessing.thumbnail($0, maxPixel: 320) }
            .map { [$0] } ?? []
        copy.photoCount = profile.photoCount
        return copy
    }
}

enum ChatMerge {
    /// Vereinigt zwei Verläufe ohne Dubletten, chronologisch sortiert.
    static func merge(_ existing: [ChatMessage], _ incoming: [ChatMessage]) -> [ChatMessage] {
        guard !incoming.isEmpty else { return existing }
        var byID: [String: ChatMessage] = [:]
        for message in existing { byID[message.id] = message }
        for message in incoming { byID[message.id] = message }
        return byID.values.sorted {
            $0.sentAt != $1.sentAt ? $0.sentAt < $1.sentAt : $0.id < $1.id
        }
    }
}

// MARK: - Tagesgruppen im Chat

enum ChatTimeline {
    struct Day: Identifiable, Equatable {
        let date: Date
        let messages: [ChatMessage]
        var id: Date { date }
    }

    static func days(_ messages: [ChatMessage], calendar: Calendar = .current) -> [Day] {
        var result: [Day] = []
        var currentDay: Date?
        var bucket: [ChatMessage] = []
        for message in messages {
            let day = calendar.startOfDay(for: message.sentAt)
            if day != currentDay, let currentDay {
                result.append(Day(date: currentDay, messages: bucket))
                bucket = []
            }
            currentDay = day
            bucket.append(message)
        }
        if let currentDay { result.append(Day(date: currentDay, messages: bucket)) }
        return result
    }

    static func label(for day: Date, now: Date = .now, calendar: Calendar = .current) -> String {
        if calendar.isDate(day, inSameDayAs: now) { return "Heute" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(day, inSameDayAs: yesterday) {
            return "Gestern"
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: day), to: calendar.startOfDay(for: now)).day ?? 0
        let locale = Locale(identifier: "de_DE")
        if days < 7 {
            return day.formatted(.dateTime.weekday(.wide).locale(locale))
        }
        if calendar.isDate(day, equalTo: now, toGranularity: .year) {
            return day.formatted(.dateTime.day().month(.wide).locale(locale))
        }
        return day.formatted(.dateTime.day().month(.wide).year().locale(locale))
    }
}

// MARK: - Fotos

/// Fotos vor dem Hochladen verkleinern und Vorschaubilder erzeugen —
/// über ImageIO, also ohne UIKit und threadsicher.
enum PhotoProcessing {
    /// Kantenlänge für Profilfotos — scharf auf jedem iPhone, aber klein
    /// genug, dass sechs Fotos zügig laden.
    static let uploadMaxPixel = 1_280

    static func prepareForUpload(_ data: Data) -> Data? {
        downscaled(data, maxPixel: uploadMaxPixel, quality: 0.8)
    }

    static func thumbnail(_ data: Data, maxPixel: Int) -> Data? {
        downscaled(data, maxPixel: maxPixel, quality: 0.7)
    }

    private static func downscaled(_ data: Data, maxPixel: Int, quality: Double) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return nil }
        CGImageDestinationAddImage(
            destination, image,
            [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary
        )
        guard CGImageDestinationFinalize(destination) else { return nil }
        return output as Data
    }
}
