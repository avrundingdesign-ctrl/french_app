import SwiftUI

/// Einstieg in die Tandem-Community (v2 Online): prüft das Konto, führt
/// durch die Regeln und das Anlegen des Profils und zeigt dann Entdecken,
/// Likes, Chats und Freunde.
struct CommunityRootView: View {
    enum Phase {
        case checking
        case needsAccount
        case needsProfile
        case ready(CommunityStore)
    }

    @State private var service: CommunityService = Self.isDemoLaunch
        ? MockCommunityService.persistentDemo()
        : CloudKitCommunityService()
    @State private var isDemo = Self.isDemoLaunch
    @State private var phase: Phase = .checking
    @AppStorage(CommunityRules.storageKey) private var rulesAcceptedVersion = 0

    private static var isDemoLaunch: Bool {
        DevFlags.has("--community-demo") || DevFlags.has("--community-showcase")
    }

    /// Vor Profil und Chat stehen die Verhaltensregeln — auch für Konten, die
    /// aus einem früheren Build schon ein Profil haben (Guideline 1.2).
    private var mustAcceptRules: Bool {
        switch phase {
        case .checking, .needsAccount:
            return false
        case .needsProfile, .ready:
            return CommunityRules.mustAccept(acceptedVersion: rulesAcceptedVersion)
        }
    }

    var body: some View {
        Group {
            if mustAcceptRules {
                NavigationStack {
                    CommunityRulesView {
                        rulesAcceptedVersion = CommunityRules.currentVersion
                    }
                    .navigationTitle("Tandem")
                    .navigationBarTitleDisplayMode(.inline)
                }
            } else {
                switch phase {
                case .checking:
                    NavigationStack {
                        ProgressView("Verbinde …")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.background)
                            .navigationTitle("Tandem")
                            .navigationBarTitleDisplayMode(.inline)
                    }
                case .needsAccount:
                    NavigationStack {
                        accountHint
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Theme.background)
                            .navigationTitle("Tandem")
                            .navigationBarTitleDisplayMode(.inline)
                    }
                case .needsProfile:
                    ProfileSetupFlow(
                        service: service,
                        initialStep: DevFlags.value(after: "--setup-step")
                            .flatMap(Int.init)
                            .flatMap(ProfileSetupFlow.Step.init(rawValue:)) ?? .basics
                    ) { profile in
                        phase = .ready(CommunityStore(service: service, me: profile, isDemo: isDemo))
                    }
                case .ready(let store):
                    CommunityHomeView(store: store) {
                        phase = .needsProfile
                    }
                    .id(store.me.id)
                }
            }
        }
        .task { await start() }
    }

    private func start() async {
        guard case .checking = phase else { return }
        if DevFlags.has("--community-showcase"), let mock = service as? MockCommunityService {
            rulesAcceptedVersion = CommunityRules.currentVersion
            if DevFlags.has("--community-setup") {
                try? await mock.deleteMyProfile(CommunityProfile(id: "demo_me", displayName: "", nativeLanguage: .german))
                phase = .needsProfile
                return
            }
            if let me = try? await mock.seedShowcase() {
                phase = .ready(CommunityStore(service: mock, me: me, isDemo: true))
                return
            }
        }
        if await service.accountAvailable() {
            if let profile = try? await service.loadMyProfile() {
                phase = .ready(CommunityStore(service: service, me: profile, isDemo: isDemo))
            } else {
                phase = .needsProfile
            }
        } else {
            phase = .needsAccount
        }
    }

    private var accountHint: some View {
        VStack(spacing: 16) {
            FoxView(mood: .wave, size: 120)
            Text("Anmeldung über iCloud")
                .font(.title3.bold())
            Text("Dein Tandem-Konto läuft über deine Apple-ID — ohne extra Passwort. Melde dich in den iOS-Einstellungen bei iCloud an und komm zurück.\n\nOder probiere die Community im Demo-Modus mit simulierten Partnern aus — dein Demo-Profil, deine Chats und Freundschaften bleiben gespeichert.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Button {
                Task {
                    let demo = MockCommunityService.persistentDemo()
                    service = demo
                    isDemo = true
                    if let profile = try? await demo.loadMyProfile() {
                        phase = .ready(CommunityStore(service: demo, me: profile, isDemo: true))
                    } else {
                        phase = .needsProfile
                    }
                }
            } label: {
                Text("Demo-Modus starten")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.chunky())
            .padding(.horizontal, 40)
        }
    }
}

// MARK: - Verhaltensregeln

/// Steht vor Profil und Chat: Regeln lesen, Alter bestätigen, zustimmen.
/// Ohne Zustimmung bleibt die Community zu — der Rest der App nicht.
struct CommunityRulesView: View {
    let onAccept: () -> Void

    @State private var confirmedAge = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(spacing: 10) {
                    FoxView(mood: .happy, size: 96)
                    Text("Regeln fürs Tandem")
                        .font(.title3.bold())
                    Text("Im Tandem schreibst du mit echten Menschen. Damit das für alle angenehm bleibt, gelten diese Regeln.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 20)

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(CommunityRules.points, id: \.text) { point in
                        Label {
                            Text(point.text)
                        } icon: {
                            Image(systemName: point.icon)
                                .foregroundStyle(Theme.accent)
                        }
                    }
                }
                .font(.footnote)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    Theme.surface,
                    in: RoundedRectangle(cornerRadius: 14)
                )

                Toggle(isOn: $confirmedAge) {
                    Text("Ich bin mindestens \(CommunityRules.minimumAge) Jahre alt.")
                        .font(.subheadline)
                }

                Button {
                    onAccept()
                } label: {
                    Text("Regeln akzeptieren")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.chunky())
                .disabled(!confirmedAge)

                Text("Du kannst jederzeit Profile melden und blockieren. Gemeldete Inhalte prüfen wir und entfernen sie bei Verstößen; die betroffenen Konten werden gesperrt.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Link("Datenschutzerklärung", destination: URL(string: "https://trin.studio/datenschutz.html")!)
                    .font(.caption)
            }
            .padding(24)
        }
        .background(Theme.background)
    }
}

