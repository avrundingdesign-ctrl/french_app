import SwiftUI
import SwiftData

/// Ersteinstieg ohne Reibung (Spec Screen 1): kein Login, Anfänger starten
/// automatisch bei A1. Abgefragt werden nur Kursrichtung und Tagespensum.
struct OnboardingView: View {
    @Bindable var settings: UserSettings
    /// Dev-Flag `--onboarding-page <0…3>` für Screenshots.
    @State private var page: Int = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "--onboarding-page"), arguments.indices.contains(index + 1) else { return 0 }
        return Int(arguments[index + 1]) ?? 0
    }()
    @State private var pensum = 10
    /// Vorbelegt aus der Systemsprache: Frankophone lernen Deutsch.
    @State private var direction: CourseDirection =
        Locale.current.language.languageCode?.identifier == "fr" ? .german : .french

    private let lastPage = 3

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                directionPage.tag(0)
                welcomePage.tag(1)
                methodPage.tag(2)
                pensumPage.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))

            Button {
                if page < lastPage {
                    withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) { page += 1 }
                } else {
                    settings.courseDirection = direction
                    settings.newCardsPerDay = pensum
                    SoundFX.play(.unlock)
                    Haptics.celebrate()
                    withAnimation(.easeInOut(duration: 0.35)) {
                        settings.onboardingDone = true
                    }
                }
            } label: {
                Text(page < lastPage ? String(localized: "Weiter") : String(localized: "Los geht's!"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.chunky(page < lastPage ? Theme.accent : Theme.success))
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .background(Theme.background)
    }

    // MARK: - Kursrichtung

    private var directionPage: some View {
        VStack(spacing: 24) {
            Spacer()
            FoxView(mood: .wave, size: 150)
                .bounceIn()
            Text("Was möchtest du lernen?")
                .font(.title.weight(.black))
                .multilineTextAlignment(.center)
            Text("Wähle deine Lernsprache — die Erklärungen kommen in deiner Muttersprache.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 32)

            VStack(spacing: 12) {
                directionCard(
                    .french,
                    title: "Französisch lernen",
                    subtitle: "Ich spreche Deutsch · A1–B2"
                )
                directionCard(
                    .german,
                    title: "Apprendre l'allemand",
                    subtitle: "Je parle français · A1"
                )
            }
            .padding(.horizontal, 24)
            Spacer()
            Spacer()
        }
    }

    private func directionCard(_ candidate: CourseDirection, title: String, subtitle: String) -> some View {
        Button {
            direction = candidate
        } label: {
            HStack(spacing: 14) {
                FlagBadge(direction: candidate, height: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(Color.primary)
                    Text(subtitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: direction == candidate ? "checkmark.circle.fill" : "circle")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(direction == candidate ? Theme.accent : Theme.surfaceEdge)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(16)
        }
        .buttonStyle(OptionTileStyle(state: direction == candidate ? .selected : .idle))
        .pop(trigger: direction == candidate, scale: 1.03)
    }

    // MARK: - Info-Seiten

    private var welcomePage: some View {
        OnboardingPage(
            mood: .happy,
            inCar: true,
            title: direction == .german ? "Willkommen ! Bienvenue !" : "Bienvenue !",
            text: direction == .german
                ? String(localized: "Deutsch lernen — Schritt für Schritt, komplett offline.\n\nDu startest ganz vorne: keine Vorkenntnisse nötig.")
                : String(localized: "Französisch lernen von A1 bis B2 — Schritt für Schritt, komplett offline.\n\nDu startest ganz vorne: keine Vorkenntnisse nötig.")
        )
    }

    private var methodPage: some View {
        OnboardingPage(
            mood: .thinking,
            title: String(localized: "Ohne Druck, mit System"),
            text: String(localized: "Kurze Lektionen führen dich durch Vokabeln und Grammatik — mit Erklärungen in deiner Muttersprache.\n\nGelernte Wörter wiederholst du genau dann, wenn du sie zu vergessen drohst (Spaced Repetition).\n\nKeine Streaks, keine Ligen, keine Leben — nur dein Fortschritt zählt.")
        )
    }

    private var pensumPage: some View {
        VStack(spacing: 24) {
            Spacer()
            FoxView(mood: .cheer, size: 150)
            Text("Dein Tagespensum")
                .font(.title.weight(.black))
            Text("Wie viele neue Wörter möchtest du pro Tag im Training dazunehmen? Du kannst das jederzeit in den Einstellungen ändern.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 32)

            HStack(spacing: 10) {
                pensumTile(5, label: String(localized: "Locker"))
                pensumTile(10, label: String(localized: "Solide"))
                pensumTile(20, label: String(localized: "Ambitioniert"))
            }
            .padding(.horizontal, 24)
            Spacer()
            Spacer()
        }
    }

    private func pensumTile(_ value: Int, label: String) -> some View {
        Button {
            pensum = value
        } label: {
            VStack(spacing: 2) {
                Text("\(value)")
                    .font(.system(.title, design: .rounded, weight: .black))
                Text(label)
                    .font(.caption.weight(.heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .padding(.horizontal, 4)
        }
        .buttonStyle(OptionTileStyle(state: pensum == value ? .selected : .idle))
        .pop(trigger: pensum == value, scale: 1.06)
        .accessibilityLabel(Text("\(label), \(value)"))
    }
}

private struct OnboardingPage: View {
    let mood: FoxMood
    var inCar = false
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            if inCar {
                FoxCarView(mood: mood, isDriving: true, size: 220)
            } else {
                FoxView(mood: mood, size: 150)
            }
            Text(title)
                .font(.title.weight(.black))
                .multilineTextAlignment(.center)
            Text(text)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 32)
            Spacer()
            Spacer()
        }
    }
}
