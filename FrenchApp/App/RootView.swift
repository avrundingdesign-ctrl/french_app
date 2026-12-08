import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var settingsList: [UserSettings]
    @AppStorage("appearance") private var appearance = "system"
    /// Dev-Flag für Screenshots: öffnet die Paywall direkt beim Start.
    @State private var showPaywallDebug = ProcessInfo.processInfo.arguments.contains("--show-paywall")
    /// Vokabel-Quiz aus dem Widget (Link `frenchapp://vokabel-quiz`); Dev-Flag `--widget-quiz`.
    @State private var showVocabQuiz = ProcessInfo.processInfo.arguments.contains("--widget-quiz")

    var body: some View {
        Group {
            if ProcessInfo.processInfo.arguments.contains("--mascot-gallery") {
                DesignGalleryView()
            } else if ProcessInfo.processInfo.arguments.contains("--widget-gallery") {
                VocabQuizGalleryView()
            } else if let settings = settingsList.first {
                if settings.onboardingDone {
                    MainTabView()
                } else {
                    OnboardingView(settings: settings)
                }
            } else {
                Theme.background.ignoresSafeArea()
            }
        }
        .sheet(isPresented: $showPaywallDebug) {
            PaywallView()
        }
        .sheet(isPresented: $showVocabQuiz) {
            VocabQuizAnswerView()
        }
        .onOpenURL { url in
            if VocabQuiz.isDeepLink(url) { showVocabQuiz = true }
        }
        .task {
            let settings = settingsList.first ?? UserSettings.fetchOrCreate(in: context)
            // Dev-Flags für Screenshots/UI-Tests.
            if ProcessInfo.processInfo.arguments.contains("--skip-onboarding") {
                settings.onboardingDone = true
            }
            if ProcessInfo.processInfo.arguments.contains("--show-onboarding") {
                settings.onboardingDone = false
            }
            if ProcessInfo.processInfo.arguments.contains("--course-de") {
                settings.courseDirection = .german
            }
            if ProcessInfo.processInfo.arguments.contains("--course-fr") {
                settings.courseDirection = .french
            }
            VocabQuizSync.sync(context: context)
        }
        .onChange(of: scenePhase) { _, phase in
            // Neu gelernte Wörter und ein Richtungswechsel landen im Widget.
            if phase == .background { VocabQuizSync.sync(context: context) }
        }
        .preferredColorScheme(colorScheme)
        .tint(Theme.accent)
        .fontDesign(.rounded)
    }

    private var colorScheme: ColorScheme? {
        switch appearance {
        case "light": return .light
        case "dark": return .dark
        default: return nil
        }
    }
}

struct MainTabView: View {
    @Query private var reviewStates: [ReviewState]
    @Query private var settingsList: [UserSettings]

    private var dueCount: Int {
        guard let settings = settingsList.first else { return 0 }
        // Nur Karten der aktiven Kursrichtung zählen.
        let mine = reviewStates.filter { settings.courseDirection.owns(storageID: $0.vocabID) }
        return SRSService.dueCount(states: mine, settings: settings)
    }

    /// Dev-Flag `--tab <0…4>`: startet direkt in einem Tab (Screenshots).
    @State private var selection: Int = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "--tab"), arguments.indices.contains(index + 1) else { return 0 }
        return Int(arguments[index + 1]) ?? 0
    }()

    var body: some View {
        TabView(selection: $selection) {
            HomePathView()
                .tabItem { Label("Lernen", systemImage: "map.fill") }
                .tag(0)

            ReviewHubView()
                .tabItem { Label("Training", systemImage: "rectangle.stack.fill") }
                .badge(dueCount)
                .tag(1)

            GrammarListView()
                .tabItem { Label("Grammatik", systemImage: "text.book.closed.fill") }
                .tag(2)

            CommunityRootView()
                .tabItem { Label("Tandem", systemImage: "globe.europe.africa.fill") }
                .tag(3)

            ProfileView()
                .tabItem { Label("Profil", systemImage: "person.fill") }
                .tag(4)
        }
        .onChange(of: selection) { _, _ in Haptics.tap() }
    }
}
