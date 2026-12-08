import SwiftUI

/// Entdecken im Bumble-Stil: ein Kartenstapel — nach rechts wischen fragt
/// ein Tandem an, nach links geht's weiter. Tippen aufs Foto blättert durch
/// die Bilder, Tippen auf den Infobereich öffnet das ganze Profil.
struct DiscoverView: View {
    let store: CommunityStore
    let showsAIPartner: Bool
    let onShowFilters: () -> Void

    @State private var detailProfile: CommunityProfile?
    @State private var noteProfile: CommunityProfile?
    /// Karte, die gerade hinausfliegt (+1 rechts, −1 links).
    @State private var flyOut: (id: String, direction: CGFloat)?

    var body: some View {
        let deck = store.deck
        VStack(spacing: 12) {
            if store.loading && !store.hasLoaded {
                Spacer()
                ProgressView()
                Spacer()
            } else if let top = deck.first {
                ZStack {
                    ForEach(Array(deck.prefix(3).enumerated().reversed()), id: \.element.id) { index, profile in
                        SwipeCard(
                            profile: profile,
                            compatibility: store.compatibility(with: profile),
                            isTop: index == 0,
                            depth: index,
                            flyOut: flyOut?.id == profile.id ? flyOut?.direction : nil,
                            onOpen: { detailProfile = profile },
                            onDecide: { liked in decide(profile, liked: liked) }
                        )
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)

                actionBar(for: top)
            } else {
                emptyDeck
            }
        }
        .sheet(item: $detailProfile) { profile in
            ProfileDetailView(store: store, profile: profile)
        }
        .sheet(item: $noteProfile) { profile in
            LikeNoteSheet(profile: profile) { note in
                Task { await store.like(profile, note: note) }
            }
            .presentationDetents([.medium])
        }
    }

    private func decide(_ profile: CommunityProfile, liked: Bool) {
        withAnimation(.easeIn(duration: 0.22)) {
            flyOut = (profile.id, liked ? 1 : -1)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            flyOut = nil
            if liked {
                Task { await store.like(profile) }
            } else {
                store.pass(profile)
            }
        }
    }

    private func actionBar(for top: CommunityProfile) -> some View {
        HStack(spacing: 16) {
            RoundActionButton(systemImage: "arrow.uturn.backward", color: Theme.warning, size: 46) {
                withAnimation(.spring) { store.undoPass() }
            }
            .disabled(!store.canUndoPass)
            .accessibilityLabel("Zurück")
            RoundActionButton(systemImage: "xmark", color: Theme.danger, size: 64) {
                decide(top, liked: false)
            }
            .accessibilityLabel("Weiter")
            RoundActionButton(systemImage: "checkmark", color: Theme.success, size: 64) {
                decide(top, liked: true)
            }
            .accessibilityLabel("Tandem anfragen")
            RoundActionButton(systemImage: "text.bubble.fill", color: Theme.sun, size: 46) {
                noteProfile = top
            }
            .accessibilityLabel("Anfrage mit Nachricht")
        }
        .padding(.bottom, 10)
    }

    @ViewBuilder
    private var emptyDeck: some View {
        ScrollView {
            VStack(spacing: 14) {
                CommunityEmptyState(
                    mood: .thinking,
                    title: store.candidates.isEmpty ? "Gerade keine neuen Profile" : "Du hast alle gesehen",
                    text: store.candidates.isEmpty
                        ? "Sobald sich neue \(store.me.learningLanguage.label)-Muttersprachler anmelden, erscheinen sie hier."
                        : "Mit anderen Filtern oder den übersprungenen Profilen geht's weiter."
                )
                if store.filter.isActive {
                    Button("Filter anpassen", action: onShowFilters)
                        .buttonStyle(.chunkyOutlined())
                }
                if store.passedCandidateCount > 0 {
                    Button("\(store.passedCandidateCount) übersprungene Profile wieder zeigen") {
                        withAnimation(.spring) { store.resetPassed() }
                    }
                    .buttonStyle(.chunky())
                }
                if showsAIPartner {
                    AIPartnerTeaser(profile: store.me, isDemo: store.isDemo)
                        .padding(.top, 8)
                }
            }
            .padding()
        }
        .refreshable { await store.reload() }
    }
}

// MARK: - Karte

struct SwipeCard: View {
    let profile: CommunityProfile
    let compatibility: Compatibility
    let isTop: Bool
    let depth: Int
    let flyOut: CGFloat?
    let onOpen: () -> Void
    let onDecide: (Bool) -> Void

    @State private var drag: CGSize = .zero
    @State private var photoIndex = 0

    private static let threshold: CGFloat = 110

    private var offsetX: CGFloat {
        if let flyOut { return flyOut * 600 }
        return drag.width
    }

    var body: some View {
        GeometryReader { proxy in
            card(size: proxy.size)
        }
        .scaleEffect(isTop ? 1 : 1 - CGFloat(depth) * 0.04)
        .offset(y: isTop ? 0 : CGFloat(depth) * 10)
        .offset(x: offsetX, y: isTop ? drag.height * 0.2 : 0)
        .rotationEffect(.degrees(Double(offsetX / 22)), anchor: .bottom)
        .allowsHitTesting(isTop)
        .gesture(dragGesture)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: drag)
    }

    private var dragGesture: some Gesture {
        DragGesture()
            .onChanged { drag = $0.translation }
            .onEnded { value in
                let predicted = value.predictedEndTranslation.width
                if value.translation.width > Self.threshold || predicted > Self.threshold * 2.5 {
                    onDecide(true)
                } else if value.translation.width < -Self.threshold || predicted < -Self.threshold * 2.5 {
                    onDecide(false)
                }
                drag = .zero
            }
    }

    private func card(size: CGSize) -> some View {
        let photos = profile.photos
        let current = photos.indices.contains(photoIndex) ? photos[photoIndex] : photos.first
        return ZStack(alignment: .bottom) {
            Group {
                if let current, let image = UIImage(data: current) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        ProfileGradient(seed: profile.id)
                        Text(profile.initials)
                            .font(.system(size: 120, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .clipped()
            // Tippen links/rechts blättert durch die Fotos.
            .contentShape(Rectangle())
            .onTapGesture { location in
                guard photos.count > 1 else { onOpen(); return }
                if location.x > size.width / 2 {
                    photoIndex = min(photoIndex + 1, photos.count - 1)
                } else {
                    photoIndex = max(photoIndex - 1, 0)
                }
                Haptics.tap()
            }

            infoPanel
                .contentShape(Rectangle())
                .onTapGesture(perform: onOpen)
        }
        .overlay(alignment: .top) { topOverlay }
        .overlay { stamps }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Theme.surfaceEdge)
                .offset(y: Theme.edgeDepth)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(Theme.surfaceEdge, lineWidth: 2)
        )
    }

    private var topOverlay: some View {
        VStack(spacing: 8) {
            if profile.photoCount > 1 {
                HStack(spacing: 4) {
                    ForEach(0..<max(profile.photos.count, 1), id: \.self) { index in
                        Capsule()
                            .fill(.white.opacity(index == photoIndex ? 0.95 : 0.4))
                            .frame(height: 4)
                    }
                }
            }
            HStack {
                if let activity = ActivityLabel.text(profile.lastActiveAt) {
                    Label(activity, systemImage: "circle.fill")
                        .labelStyle(ActivityLabelStyle(isOnline: ActivityLabel.isOnline(profile.lastActiveAt)))
                }
                Spacer()
                if compatibility.count > 0 {
                    Label("\(compatibility.count) gemeinsam", systemImage: "heart.fill")
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Theme.success))
                }
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(.white)
        }
        .padding(12)
    }

    private var infoPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(profile.nameAndAge)
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                Spacer()
                Image(systemName: "info.circle.fill")
                    .font(.title2)
                    .opacity(0.9)
            }
            LanguagePairBadge(profile: profile, onDark: true)
            if !profile.details.jobTitle.isEmpty || !profile.details.city.isEmpty {
                Text([profile.details.jobTitle, profile.details.city].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
            }
            if let prompt = profile.details.prompts.first {
                Text("„\(prompt.answer)“")
                    .font(.subheadline.italic())
                    .lineLimit(2)
                    .opacity(0.95)
            } else if !profile.bio.isEmpty {
                Text(profile.bio)
                    .font(.subheadline)
                    .lineLimit(2)
            }
            HStack(spacing: 6) {
                ForEach(profile.interests.prefix(3), id: \.self) { key in
                    let shared = compatibility.sharedInterests.contains(key)
                    Text(InterestCatalog.chipText(for: key))
                        .font(.caption.weight(.bold))
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(shared ? Theme.success : Color.white.opacity(0.22)))
                }
            }
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.35), radius: 5, y: 2)
        .padding(18)
        .padding(.top, 50)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
        )
    }

    private var stamps: some View {
        let progress = min(1, abs(offsetX) / Self.threshold)
        return ZStack {
            stamp("TANDEM", color: Theme.success, rotation: -14)
                .opacity(offsetX > 0 ? progress : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            stamp("WEITER", color: Theme.danger, rotation: 14)
                .opacity(offsetX < 0 ? progress : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
        }
        .padding(28)
        .padding(.top, 30)
        .allowsHitTesting(false)
    }

    private func stamp(_ text: String, color: Color, rotation: Double) -> some View {
        Text(text)
            .font(.system(size: 34, weight: .black, design: .rounded))
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(color, lineWidth: 5))
            .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.85)))
            .rotationEffect(.degrees(rotation))
    }
}

// MARK: - Filter

struct DiscoveryFilterSheet: View {
    let store: CommunityStore
    @Environment(\.dismiss) private var dismiss
    @State private var draft: DiscoveryFilter = .standard
    @State private var minAge: Double = 16
    @State private var maxAge: Double = 80

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Alter: \(Int(minAge)) – \(Int(maxAge) >= DiscoveryFilter.ageRange.upperBound ? "\(Int(maxAge))+" : "\(Int(maxAge))")")
                            .font(.subheadline.weight(.semibold))
                        LabeledContent("ab") {
                            Slider(value: $minAge, in: Double(DiscoveryFilter.ageRange.lowerBound)...Double(DiscoveryFilter.ageRange.upperBound), step: 1)
                        }
                        LabeledContent("bis") {
                            Slider(value: $maxAge, in: Double(DiscoveryFilter.ageRange.lowerBound)...Double(DiscoveryFilter.ageRange.upperBound), step: 1)
                        }
                    }
                    .onChange(of: minAge) { _, value in if value > maxAge { maxAge = value } }
                    .onChange(of: maxAge) { _, value in if value < minAge { minAge = value } }
                    Toggle("Auch Profile ohne Altersangabe", isOn: $draft.includeWithoutAge)
                } header: {
                    Text("Alter")
                }

                Section("Zeig mir") {
                    MultiOptionPicker(selection: $draft.genders)
                    Text(draft.genders.isEmpty ? "Alle" : "Nur ausgewählte")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section {
                    Picker("Mindestens", selection: $draft.minLevel) {
                        Text("Egal").tag(LanguageLevel?.none)
                        ForEach(LanguageLevel.allCases) { Text($0.label).tag(Optional($0)) }
                    }
                    Picker("Höchstens", selection: $draft.maxLevel) {
                        Text("Egal").tag(LanguageLevel?.none)
                        ForEach(LanguageLevel.allCases) { Text($0.label).tag(Optional($0)) }
                    }
                } header: {
                    Text("Ihr \(store.me.nativeLanguage.label)-Niveau")
                }

                Section("Sucht") {
                    MultiOptionPicker(selection: $draft.lookingFor)
                }

                Section {
                    Toggle("Nur mit Foto", isOn: $draft.onlyWithPhoto)
                    Toggle("Nur mit gemeinsamen Interessen", isOn: $draft.onlySharedInterests)
                }

                if draft.isActive {
                    Section {
                        Button("Filter zurücksetzen", role: .destructive) {
                            draft = .standard
                            minAge = Double(DiscoveryFilter.ageRange.lowerBound)
                            maxAge = Double(DiscoveryFilter.ageRange.upperBound)
                        }
                    }
                }
            }
            .themedList()
            .navigationTitle("Filter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Anwenden") {
                        draft.minAge = Int(minAge)
                        draft.maxAge = Int(maxAge)
                        store.filter = draft
                        dismiss()
                    }
                    .fontWeight(.heavy)
                }
            }
        }
        .onAppear {
            draft = store.filter
            minAge = Double(store.filter.minAge)
            maxAge = Double(store.filter.maxAge)
        }
    }
}

// MARK: - Match-Screen

/// „Ihr seid ein Tandem!" — Vollbild mit beiden Fotos und Konfetti.
struct MatchCelebrationView: View {
    let store: CommunityStore
    let match: TandemMatch
    let onMessage: (TandemMatch) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var confetti = 0
    @State private var appeared = false

    private var partner: CommunityProfile? { store.partner(for: match) }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.accent, Theme.success],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer()
                Text("Ihr seid ein Tandem!")
                    .font(.system(size: 36, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .bounceIn()
                Text("Du und \(partner?.firstName ?? "dein Partner") wollt miteinander üben. Schreib die erste Nachricht — auf \(store.me.learningLanguage.label)!")
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.92))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)

                HStack(spacing: -24) {
                    ProfileAvatar(profile: store.me, size: 130)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 5))
                        .rotationEffect(.degrees(appeared ? -8 : -30))
                        .offset(x: appeared ? 0 : -120)
                    ProfileAvatar(profile: partner, size: 130)
                        .overlay(Circle().strokeBorder(.white, lineWidth: 5))
                        .rotationEffect(.degrees(appeared ? 8 : 30))
                        .offset(x: appeared ? 0 : 120)
                }
                .animation(.spring(response: 0.55, dampingFraction: 0.6), value: appeared)
                .padding(.vertical, 10)

                if let partner {
                    let compatibility = store.compatibility(with: partner)
                    if !compatibility.sharedInterests.isEmpty {
                        Text("Gemeinsam: " + compatibility.sharedInterests.prefix(3).map(InterestCatalog.chipText(for:)).joined(separator: "  "))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(.white.opacity(0.2)))
                    }
                }
                Spacer()
                VStack(spacing: 12) {
                    Button {
                        dismiss()
                        onMessage(match)
                    } label: {
                        Label("Nachricht schreiben", systemImage: "bubble.left.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.chunky(Theme.fox))
                    Button {
                        dismiss()
                    } label: {
                        Text("Weiter entdecken")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.chunkyGhost(.white))
                }
                .padding(.horizontal, 30)
                .padding(.bottom, 20)
            }

            ConfettiView(trigger: confetti)
                .ignoresSafeArea()
        }
        .onAppear {
            appeared = true
            confetti += 1
            SoundFX.play(.complete)
        }
    }
}

// MARK: - KI-Partner als Auffangkarte

struct AIPartnerTeaser: View {
    let profile: CommunityProfile
    let isDemo: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Kein Partner in Sicht?", systemImage: "sparkles")
                .font(.headline)
            Text("Üb solange mit dem KI-Gesprächspartner — jederzeit verfügbar, antwortet sofort auf \(profile.learningLanguage.label).")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            NavigationLink {
                AIChatView(profile: profile, isDemo: isDemo)
            } label: {
                Text("Mit KI chatten")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.chunky())
        }
        .padding(16)
        .background(ComicPanel())
    }
}
