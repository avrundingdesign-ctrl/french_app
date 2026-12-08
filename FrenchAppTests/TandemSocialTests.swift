import XCTest
@testable import FrenchApp

/// Bumble-artige Community: Beziehungen (Like → Tandem → Freundschaft),
/// Profile, Entdecken-Filter, Chat-Archiv und der gespeicherte Demo-Modus.
final class TandemSocialTests: XCTestCase {

    private let me = "me"
    private let other = "other"
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    private func like(_ from: String, _ to: String, _ offset: TimeInterval, note: String? = nil) -> TandemLike {
        TandemLike(likerID: from, likedID: to, createdAt: t0.addingTimeInterval(offset), note: note)
    }

    private func intent(_ owner: String, _ friend: String, _ offset: TimeInterval) -> FriendIntent {
        FriendIntent(ownerID: owner, friendID: friend, createdAt: t0.addingTimeInterval(offset))
    }

    private func ending(_ owner: String, _ other: String, _ offset: TimeInterval) -> TandemEnding {
        TandemEnding(ownerID: owner, otherID: other, endedAt: t0.addingTimeInterval(offset))
    }

    private func makeProfile(
        id: String = "p",
        native: TandemLanguage = .french,
        interests: [String] = [],
        age: Int? = nil,
        configure: (inout ProfileDetails) -> Void = { _ in }
    ) -> CommunityProfile {
        var details = ProfileDetails()
        if let age {
            details.birthDate = Calendar.current.date(byAdding: .day, value: -(age * 365 + 30), to: .now)
        }
        configure(&details)
        return CommunityProfile(
            id: id, displayName: "Name \(id)", interests: interests,
            nativeLanguage: native, details: details
        )
    }

    // MARK: - Ableitung der Beziehungen

    func testSingleLikeIsAPendingRequest() {
        let matches = TandemResolver.matches(
            for: me, likes: [like(other, me, 0, note: "Salut !")], friendIntents: [], endings: []
        )
        XCTAssertEqual(matches.count, 1)
        let match = matches[0]
        XCTAssertEqual(match.status, .pending)
        XCTAssertTrue(match.isIncoming(for: me))
        XCTAssertFalse(match.isOutgoing(for: me))
        XCTAssertTrue(match.isOutgoing(for: other))
        XCTAssertEqual(match.note, "Salut !")
    }

    func testMutualLikesMakeATandemWithStableID() {
        let likes = [like(me, other, 0, note: "Hallo"), like(other, me, 60)]
        let mine = TandemResolver.matches(for: me, likes: likes, friendIntents: [], endings: [])
        let theirs = TandemResolver.matches(for: other, likes: likes, friendIntents: [], endings: [])

        XCTAssertEqual(mine.count, 1)
        XCTAssertEqual(mine[0].status, .accepted)
        XCTAssertEqual(mine[0].requesterID, me, "Wer zuerst geliked hat, hat angefragt")
        XCTAssertEqual(mine[0].matchedAt, t0.addingTimeInterval(60))
        XCTAssertEqual(mine[0].note, "Hallo")
        XCTAssertEqual(mine[0].id, theirs[0].id, "Beide Seiten leiten dieselbe Chat-ID ab")
    }

    func testFriendshipNeedsBothSides() {
        let likes = [like(me, other, 0), like(other, me, 10)]
        let oneSided = TandemResolver.matches(
            for: me, likes: likes, friendIntents: [intent(me, other, 100)], endings: []
        )[0]
        XCTAssertEqual(oneSided.friendship(for: me), .sent(t0.addingTimeInterval(100)))
        XCTAssertEqual(oneSided.friendship(for: other), .received(t0.addingTimeInterval(100)))
        XCTAssertFalse(oneSided.isFriends)

        let mutual = TandemResolver.matches(
            for: me, likes: likes,
            friendIntents: [intent(me, other, 100), intent(other, me, 200)], endings: []
        )[0]
        XCTAssertTrue(mutual.isFriends)
        XCTAssertEqual(mutual.friendsSince, t0.addingTimeInterval(200))
        XCTAssertEqual(mutual.friendship(for: other), .friends(since: t0.addingTimeInterval(200)))
    }

    func testPendingRequestsCannotBeFriends() {
        let match = TandemResolver.matches(
            for: me, likes: [like(me, other, 0)], friendIntents: [intent(other, me, 5)], endings: []
        )[0]
        XCTAssertEqual(match.friendship(for: me), .none)
        XCTAssertFalse(match.isFriends)
    }

    /// Der Grabstein gilt für beide Seiten — auch wenn die Gegenseite ihre
    /// eigenen Records (die nur sie löschen darf) noch nicht entfernt hat.
    func testEndingHidesEverythingBeforeIt() {
        let likes = [like(me, other, 0), like(other, me, 10)]
        let intents = [intent(me, other, 20), intent(other, me, 30)]
        let endings = [ending(other, me, 40)]
        XCTAssertTrue(TandemResolver.matches(for: me, likes: likes, friendIntents: intents, endings: endings).isEmpty)
        XCTAssertTrue(TandemResolver.matches(for: other, likes: likes, friendIntents: intents, endings: endings).isEmpty)
    }

    /// Nach einem Ende können zwei Menschen neu zusammenfinden — mit frischer
    /// Chat-ID, damit alte Nachrichten nicht wieder auftauchen.
    func testRematchAfterEndingGetsAFreshChat() {
        let before = TandemResolver.matches(
            for: me, likes: [like(me, other, 0), like(other, me, 10)], friendIntents: [], endings: []
        )[0]
        let after = TandemResolver.matches(
            for: me,
            likes: [like(me, other, 100), like(other, me, 10), like(other, me, 200)],
            friendIntents: [intent(other, me, 30)],
            endings: [ending(me, other, 50)]
        )
        XCTAssertEqual(after.count, 1)
        XCTAssertEqual(after[0].status, .accepted)
        XCTAssertNotEqual(after[0].id, before.id)
        XCTAssertEqual(after[0].friendship(for: me), .none, "Alte Freundschaftswünsche zählen nicht mehr")
    }

    func testDeclinedRequestDisappearsForTheRequester() {
        let matches = TandemResolver.matches(
            for: other, likes: [like(other, me, 0)], friendIntents: [], endings: [ending(me, other, 5)]
        )
        XCTAssertTrue(matches.isEmpty)
    }

    func testPairKeyIsOrderIndependent() {
        XCTAssertEqual(TandemResolver.pairKey("a", "b"), TandemResolver.pairKey("b", "a"))
    }

    // MARK: - Freundschaft vorschlagen

    func testSuggestionAfterARealConversation() {
        let match = TandemResolver.matches(
            for: me, likes: [like(me, other, 0), like(other, me, 1)], friendIntents: [], endings: []
        )[0]
        func messages(mine: Int, theirs: Int) -> [ChatMessage] {
            (0..<mine).map { ChatMessage(id: "m\($0)", matchID: match.id, senderProfileID: me, text: "x", language: .french, sentAt: t0) }
                + (0..<theirs).map { ChatMessage(id: "t\($0)", matchID: match.id, senderProfileID: other, text: "y", language: .german, sentAt: t0) }
        }
        let needed = FriendshipSuggestion.minimumMessagesEach
        XCTAssertFalse(FriendshipSuggestion.shouldSuggest(match: match, messages: messages(mine: 10, theirs: needed - 1), viewerID: me, dismissedAtCount: nil))
        XCTAssertTrue(FriendshipSuggestion.shouldSuggest(match: match, messages: messages(mine: needed, theirs: needed), viewerID: me, dismissedAtCount: nil))

        // „Später" → erst nach vielen weiteren Nachrichten wieder.
        let count = needed * 2
        XCTAssertFalse(FriendshipSuggestion.shouldSuggest(match: match, messages: messages(mine: needed, theirs: needed), viewerID: me, dismissedAtCount: count))
        let more = messages(mine: needed + 10, theirs: needed + 10)
        XCTAssertTrue(FriendshipSuggestion.shouldSuggest(match: match, messages: more, viewerID: me, dismissedAtCount: count))

        var friends = match
        friends.friendIntents = [me: t0, other: t0]
        XCTAssertFalse(FriendshipSuggestion.shouldSuggest(match: friends, messages: more, viewerID: me, dismissedAtCount: nil))
    }

    func testDeclinedFriendRequestOnlyHidesThatRequest() {
        let suite = "test.community.friendprefs"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let prefs = FriendshipPreferences(defaults: defaults)

        prefs.decline(matchID: "m1", requestDate: t0)
        XCTAssertTrue(prefs.isDeclined(matchID: "m1", requestDate: t0))
        XCTAssertFalse(prefs.isDeclined(matchID: "m1", requestDate: t0.addingTimeInterval(60)), "Neue Anfrage erscheint wieder")
        XCTAssertFalse(prefs.isDeclined(matchID: "m2", requestDate: t0))

        prefs.dismissSuggestion(matchID: "m1", atCount: 8)
        XCTAssertEqual(prefs.suggestionDismissedAtCount(matchID: "m1"), 8)
    }

    // MARK: - Mock-Service: kompletter Ablauf

    private func makeService() async throws -> (MockCommunityService, CommunityProfile) {
        let service = MockCommunityService()
        var draft = ProfileDraft()
        draft.displayName = "Alex"
        draft.nativeLanguage = .german
        draft.interests = ["cooking", "film"]
        let profile = try await service.saveProfile(draft)
        return (service, profile)
    }

    func testLikeChatAndBecomeFriends() async throws {
        let (service, me) = try await makeService()
        let partner = try await service.candidates(for: me)[0]

        let match = try await service.requestMatch(from: me, to: partner, note: "Salut !")
        XCTAssertEqual(match.status, .accepted, "Demo-Partner liken sofort zurück")
        XCTAssertEqual(match.note, "Salut !")

        _ = try await service.send(text: "Bonjour", language: .french, in: match, from: me)
        let befriended = try await service.requestFriendship(in: match, from: me)
        XCTAssertTrue(befriended.isFriends, "Im Test-Mock nimmt der Partner sofort an")

        let reloaded = try await service.matches(for: me).first { $0.id == match.id }
        XCTAssertEqual(reloaded?.isFriends, true)

        // Freundschaft beenden lässt Tandem und Verlauf bestehen.
        let unfriended = try await service.removeFriendship(in: befriended, by: me)
        XCTAssertFalse(unfriended.isFriends)
        XCTAssertEqual(unfriended.status, .accepted)
        let history = try await service.messages(for: unfriended)
        XCTAssertFalse(history.isEmpty)
    }

    func testDismissRemovesTheRelationshipForBothSides() async throws {
        let (service, me) = try await makeService()
        let candidates = try await service.candidates(for: me)
        let first = candidates[0], second = candidates[1]

        _ = try await service.requestMatch(from: first, to: me, note: nil)
        _ = try await service.requestMatch(from: second, to: me, note: nil)
        for match in try await service.matches(for: me) {
            try await service.dismissRequest(match, by: me)
        }
        let mine = try await service.matches(for: me)
        let theirs = try await service.matches(for: first)
        XCTAssertTrue(mine.isEmpty, "Abgelehnt = für mich weg")
        XCTAssertTrue(theirs.isEmpty, "… und für die Gegenseite")
    }

    func testMessagesSinceOnlyReturnsNewer() async throws {
        let (service, me) = try await makeService()
        let partner = try await service.candidates(for: me)[0]
        let match = try await service.requestMatch(from: me, to: partner)
        let all = try await service.messages(for: match)
        let cutoff = try XCTUnwrap(all.last?.sentAt)
        let sent = try await service.send(text: "Encore", language: .french, in: match, from: me)

        let newer = try await service.messages(for: match, since: cutoff)
        XCTAssertEqual(newer.map(\.id), [sent.id])
    }

    func testEndingAFriendshipTandemClearsEverything() async throws {
        let (service, me) = try await makeService()
        let partner = try await service.candidates(for: me)[0]
        let match = try await service.requestMatch(from: me, to: partner)
        let friends = try await service.requestFriendship(in: match, from: me)
        XCTAssertTrue(friends.isFriends)

        try await service.endMatch(friends, by: me)
        let remaining = try await service.matches(for: me)
        let history = try await service.messages(for: friends)
        XCTAssertTrue(remaining.isEmpty)
        XCTAssertTrue(history.isEmpty)

        // Neu anfragen → frischer Chat ohne alte Freundschaft. (Kurz warten:
        // Chat-IDs sind millisekundengenau, ein Mensch ist nie so schnell.)
        try await Task.sleep(for: .milliseconds(5))
        let again = try await service.requestMatch(from: me, to: partner)
        XCTAssertNotEqual(again.id, match.id)
        XCTAssertFalse(again.isFriends)
    }

    func testDismissIsNotABlock() async throws {
        let service = MockCommunityService()
        var draft = ProfileDraft()
        draft.displayName = "Alex"
        draft.nativeLanguage = .german
        let me = try await service.saveProfile(draft)
        let candidates = try await service.candidates(for: me)
        let target = candidates[0]

        // Eigener Like ohne Antwort (direkt über den Store gebaut).
        try await service.dismissRequest(
            TandemMatch(id: "x", requesterID: me.id, partnerID: target.id, status: .pending, createdAt: .now),
            by: me
        )
        let afterDismiss = try await service.candidates(for: me)
        XCTAssertTrue(afterDismiss.contains { $0.id == target.id }, "Abgelehnt ≠ blockiert")
    }

    func testDemoStateSurvivesRestart() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tandem-demo-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }

        let first = MockCommunityService(storageURL: url)
        var draft = ProfileDraft()
        draft.displayName = "Alex"
        draft.nativeLanguage = .german
        draft.details.prompts = [ProfilePrompt(id: "why_learning", answer: "Pour la Provence")]
        let me = try await first.saveProfile(draft)
        let partner = try await first.candidates(for: me)[0]
        let match = try await first.requestMatch(from: me, to: partner)
        _ = try await first.send(text: "Je reste là !", language: .french, in: match, from: me)
        _ = try await first.requestFriendship(in: match, from: me)

        let second = MockCommunityService(storageURL: url)
        let restored = try await second.loadMyProfile()
        XCTAssertEqual(restored?.displayName, "Alex")
        XCTAssertEqual(restored?.details.prompts.first?.answer, "Pour la Provence")
        let matches = try await second.matches(for: me)
        XCTAssertEqual(matches.count, 1)
        XCTAssertTrue(matches[0].isFriends, "Freundschaft übersteht den Neustart")
        let history = try await second.messages(for: matches[0])
        XCTAssertTrue(history.contains { $0.text == "Je reste là !" }, "Verlauf übersteht den Neustart")
    }

    func testLivelyDemoSeedsIncomingLikes() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tandem-lively-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let service = MockCommunityService(storageURL: url, isLively: true)
        var draft = ProfileDraft()
        draft.displayName = "Alex"
        let me = try await service.saveProfile(draft)
        let incoming = try await service.matches(for: me).filter { $0.isIncoming(for: me.id) }
        XCTAssertEqual(incoming.count, 2)
        XCTAssertTrue(incoming.contains { $0.note != nil }, "Eine Anfrage kommt mit Nachricht")
    }

    func testShowcaseHasFriendsChatsAndLikes() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tandem-showcase-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let service = MockCommunityService(storageURL: url, isLively: true)
        let me = try await service.seedShowcase()
        let matches = try await service.matches(for: me)
        XCTAssertEqual(matches.filter(\.isFriends).count, 1)
        XCTAssertEqual(matches.filter { $0.status == .accepted }.count, 3)
        XCTAssertEqual(matches.filter { $0.isIncoming(for: me.id) }.count, 2)
        XCTAssertEqual(matches.filter { $0.isOutgoing(for: me.id) }.count, 1)
        let friend = try XCTUnwrap(matches.first(where: \.isFriends))
        let history = try await service.messages(for: friend)
        XCTAssertGreaterThan(history.count, 10)
    }

    // MARK: - Profile

    func testDetailsJSONRoundTripAndTolerantDecoding() throws {
        var details = ProfileDetails()
        details.city = "Lyon"
        details.learningLevel = .b1
        details.lookingFor = [.tandem, .friendship]
        details.prompts = [ProfilePrompt(id: "favorite_word", answer: "Fernweh")]
        details.starSign = .leo
        let json = try XCTUnwrap(details.encodedJSON())
        XCTAssertEqual(ProfileDetails.decode(json: json), details)

        // Unbekannte Werte (neuere App-Version) kippen nur das eine Feld.
        let future = #"{"city":"Paris","learningLevel":"z9","lookingFor":["tandem","teleport"],"unknownKey":1}"#
        let decoded = ProfileDetails.decode(json: future)
        XCTAssertEqual(decoded.city, "Paris")
        XCTAssertNil(decoded.learningLevel)
        XCTAssertEqual(decoded.lookingFor, [.tandem])

        XCTAssertEqual(ProfileDetails.decode(json: nil), ProfileDetails())
        XCTAssertEqual(ProfileDetails.decode(json: "kaputt"), ProfileDetails())
    }

    func testProfileSurvivesJSONRoundTrip() throws {
        let profile = makeProfile(id: "x", interests: ["cooking"], age: 30) { $0.city = "Köln" }
        let data = try JSONEncoder().encode(profile)
        XCTAssertEqual(try JSONDecoder().decode(CommunityProfile.self, from: data), profile)
    }

    func testAgeAndValidation() {
        var draft = ProfileDraft()
        XCTAssertNotNil(draft.validationIssue, "Name fehlt")
        draft.displayName = "Anna"
        XCTAssertTrue(draft.isValid)

        draft.details.birthDate = Calendar.current.date(byAdding: .year, value: -15, to: .now)
        XCTAssertFalse(draft.isValid, "Unter dem Mindestalter")
        draft.details.birthDate = Calendar.current.date(byAdding: .year, value: -30, to: .now)
        XCTAssertTrue(draft.isValid)
        XCTAssertEqual(draft.previewProfile().age, 30)
        XCTAssertEqual(draft.previewProfile().nameAndAge, "Anna, 30")

        draft.bio = String(repeating: "a", count: ProfileLimits.bioLength + 1)
        XCTAssertFalse(draft.isValid)
    }

    func testProfileStrengthGrowsWithContent() {
        var draft = ProfileDraft()
        draft.displayName = "Anna"
        XCTAssertEqual(ProfileStrength.score(draft), 0)
        XCTAssertFalse(ProfileStrength.tips(draft).isEmpty)

        draft.photos = [Data([1]), Data([2]), Data([3])]
        draft.bio = String(repeating: "Ich lerne gern. ", count: 4)
        draft.interests = ["cooking", "film", "travel"]
        draft.details.prompts = [ProfilePrompt(id: "a", answer: "x"), ProfilePrompt(id: "b", answer: "y")]
        draft.details.learningLevel = .a2
        draft.details.lookingFor = [.tandem]
        draft.details.goals = [.travel]
        draft.details.city = "Köln"
        draft.details.birthDate = Calendar.current.date(byAdding: .year, value: -30, to: .now)
        XCTAssertEqual(ProfileStrength.score(draft), 100)
        XCTAssertTrue(ProfileStrength.tips(draft).isEmpty)
    }

    func testListProfilesCountUnloadedPhotos() {
        let listVersion = CommunityProfile(
            id: "x", displayName: "X", nativeLanguage: .french, photos: [Data([1])], photoCount: 4
        )
        XCTAssertTrue(listVersion.hasUnloadedPhotos)
        XCTAssertEqual(ProfileStrength.score(listVersion), 35, "Vier Fotos zählen, auch wenn nur eins geladen ist")
    }

    func testCatalogsAreConsistent() {
        let interestIDs = InterestCatalog.all.map(\.id)
        XCTAssertEqual(Set(interestIDs).count, interestIDs.count, "Interessen-IDs eindeutig")
        let promptIDs = PromptCatalog.questions.map(\.id)
        XCTAssertEqual(Set(promptIDs).count, promptIDs.count, "Prompt-IDs eindeutig")
        XCTAssertEqual(InterestCatalog.chipText(for: "Segeln"), "✨ Segeln", "Freie Hobbys bleiben lesbar")

        // Alle Demo-Profile nutzen nur Katalogeinträge und sind vollständig.
        for profile in DemoCommunityContent.profiles {
            XCTAssertTrue(profile.interests.allSatisfy { InterestCatalog.interest(for: $0) != nil }, profile.id)
            XCTAssertTrue(profile.details.prompts.allSatisfy { PromptCatalog.questions.map(\.id).contains($0.id) }, profile.id)
            XCTAssertLessThanOrEqual(profile.interests.count, ProfileLimits.maxInterests)
            XCTAssertFalse(profile.photos.isEmpty, "\(profile.id) hat Fotos")
            XCTAssertNotNil(profile.age)
        }
    }

    // MARK: - Entdecken

    func testFilterByAgeLevelAndLookingFor() {
        let viewer = makeProfile(id: "me", native: .german, interests: ["cooking"])
        let young = makeProfile(id: "young", age: 19) { $0.learningLevel = .a1; $0.lookingFor = [.tandem] }
        let older = makeProfile(id: "older", age: 40) { $0.learningLevel = .b2; $0.lookingFor = [.friendship] }
        let unknown = makeProfile(id: "unknown")

        var filter = DiscoveryFilter()
        filter.minAge = 25
        XCTAssertFalse(DiscoveryRanking.passes(young, filter: filter, viewer: viewer))
        XCTAssertTrue(DiscoveryRanking.passes(older, filter: filter, viewer: viewer))
        XCTAssertTrue(DiscoveryRanking.passes(unknown, filter: filter, viewer: viewer))
        filter.includeWithoutAge = false
        XCTAssertFalse(DiscoveryRanking.passes(unknown, filter: filter, viewer: viewer))

        filter = DiscoveryFilter()
        filter.minLevel = .b1
        XCTAssertFalse(DiscoveryRanking.passes(young, filter: filter, viewer: viewer))
        XCTAssertTrue(DiscoveryRanking.passes(older, filter: filter, viewer: viewer))
        XCTAssertFalse(DiscoveryRanking.passes(unknown, filter: filter, viewer: viewer), "Ohne Niveau-Angabe fällt raus")

        filter = DiscoveryFilter()
        filter.lookingFor = [.tandem]
        XCTAssertTrue(DiscoveryRanking.passes(young, filter: filter, viewer: viewer))
        XCTAssertFalse(DiscoveryRanking.passes(older, filter: filter, viewer: viewer))
        XCTAssertEqual(filter.activeCount, 1)
        XCTAssertTrue(filter.isActive)
        XCTAssertFalse(DiscoveryFilter().isActive)
    }

    func testDeckRanksCommonGroundFirstAndSkipsPassed() {
        let viewer = makeProfile(id: "me", native: .german, interests: ["cooking", "film", "wine"]) {
            $0.goals = [.travel]
        }
        let stranger = makeProfile(id: "stranger", interests: ["chess"])
        let soulmate = makeProfile(id: "soulmate", interests: ["cooking", "film", "wine"]) { $0.goals = [.travel] }
        let passed = makeProfile(id: "passed", interests: ["cooking"])

        let deck = DiscoveryRanking.deck(
            candidates: [stranger, passed, soulmate], viewer: viewer,
            filter: DiscoveryFilter(), passed: ["passed"]
        )
        XCTAssertEqual(deck.map(\.id), ["soulmate", "stranger"])

        let compatibility = Compatibility.between(viewer, soulmate)
        XCTAssertEqual(compatibility.sharedInterests, ["cooking", "film", "wine"])
        XCTAssertEqual(compatibility.sharedGoals, [.travel])
        XCTAssertEqual(compatibility.count, 4)
    }

    func testPassedProfilesUndoAndReset() {
        let suite = "test.community.passed"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = PassedProfilesStore(ownerID: "me", defaults: defaults)
        store.pass("a")
        store.pass("b")
        store.pass("a")
        XCTAssertEqual(store.ids, ["a", "b"])
        store.undo("b")
        XCTAssertEqual(store.ids, ["a"])
        store.reset()
        XCTAssertTrue(store.ids.isEmpty)
    }

    func testActivityLabels() {
        let now = Date.now
        XCTAssertEqual(ActivityLabel.text(now.addingTimeInterval(-60), now: now), "Gerade aktiv")
        XCTAssertTrue(ActivityLabel.isOnline(now.addingTimeInterval(-60), now: now))
        XCTAssertEqual(ActivityLabel.text(now.addingTimeInterval(-2 * 86_400), now: now), "Kürzlich aktiv")
        XCTAssertNil(ActivityLabel.text(now.addingTimeInterval(-30 * 86_400), now: now))
        XCTAssertNil(ActivityLabel.text(nil, now: now))
    }

    // MARK: - Chat-Archiv

    func testChatMergeDeduplicatesAndSorts() {
        let a = ChatMessage(id: "a", matchID: "m", senderProfileID: me, text: "1", language: .french, sentAt: t0)
        let b = ChatMessage(id: "b", matchID: "m", senderProfileID: other, text: "2", language: .german, sentAt: t0.addingTimeInterval(10))
        let c = ChatMessage(id: "c", matchID: "m", senderProfileID: me, text: "3", language: .french, sentAt: t0.addingTimeInterval(5))
        let merged = ChatMerge.merge([a, b], [b, c])
        XCTAssertEqual(merged.map(\.id), ["a", "c", "b"])
    }

    func testArchivePersistsSearchesAndPrunesEndedTandems() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let match = TandemResolver.matches(
            for: me, likes: [like(me, other, 0), like(other, me, 10)], friendIntents: [], endings: []
        )[0]
        let partner = makeProfile(id: other)
        let archive = ChatArchive(ownerID: me, directory: directory)
        await archive.merge([
            ChatMessage(id: "1", matchID: match.id, senderProfileID: other, text: "J'adore le fromage", language: .german, sentAt: t0),
            ChatMessage(id: "2", matchID: match.id, senderProfileID: me, text: "Moi aussi !", language: .french, sentAt: t0.addingTimeInterval(5)),
        ], match: match, partner: partner)

        // Neue Instanz liest von der Platte.
        let reopened = ChatArchive(ownerID: me, directory: directory)
        let stored = await reopened.messages(matchID: match.id)
        XCTAssertEqual(stored.count, 2)
        let conversation = await reopened.conversation(matchID: match.id)
        XCTAssertEqual(conversation?.partner?.displayName, partner.displayName, "Person wird mitgespeichert")

        let hits = await reopened.search("FROMAGE")
        XCTAssertEqual(hits.map(\.message.id), ["1"])

        // Tandem beendet → Gespräch fliegt raus.
        await reopened.sync(matches: [], partners: [:], viewerID: me)
        let afterPrune = await reopened.messages(matchID: match.id)
        XCTAssertTrue(afterPrune.isEmpty)
    }

    func testTimelineGroupsByDay() {
        let calendar = Calendar(identifier: .gregorian)
        let day1 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 10))!
        let day1b = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 22))!
        let day2 = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 9))!
        let messages = [day1, day1b, day2].enumerated().map {
            ChatMessage(id: "\($0.offset)", matchID: "m", senderProfileID: me, text: "x", language: .french, sentAt: $0.element)
        }
        let days = ChatTimeline.days(messages, calendar: calendar)
        XCTAssertEqual(days.count, 2)
        XCTAssertEqual(days[0].messages.count, 2)
        XCTAssertEqual(days[1].messages.count, 1)

        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 12))!
        XCTAssertEqual(ChatTimeline.label(for: day2, now: now, calendar: calendar), "Heute")
        XCTAssertEqual(
            ChatTimeline.label(for: calendar.date(byAdding: .day, value: -1, to: now)!, now: now, calendar: calendar),
            "Gestern"
        )
    }

    func testConversationStats() {
        let calendar = Calendar(identifier: .gregorian)
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 10))!
        let messages = [0, 1, 26, 50].enumerated().map { index, hours in
            ChatMessage(
                id: "\(index)", matchID: "m", senderProfileID: index.isMultiple(of: 2) ? me : other,
                text: "x", language: .french, sentAt: start.addingTimeInterval(Double(hours) * 3600)
            )
        }
        let stats = ConversationStats.compute(messages: messages, viewerID: me, calendar: calendar)
        XCTAssertEqual(stats.total, 4)
        XCTAssertEqual(stats.mine, 2)
        XCTAssertEqual(stats.theirs, 2)
        XCTAssertEqual(stats.activeDays, 3)
        XCTAssertEqual(stats.firstMessageAt, start)
    }
}
