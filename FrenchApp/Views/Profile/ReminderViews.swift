import SwiftUI
import UIKit

// MARK: - Abschnitt in den Einstellungen

struct ReminderSection: View {
    let direction: CourseDirection

    @AppStorage(Reminder.enabledKey) private var enabled = false
    @AppStorage(Reminder.minutesKey) private var minutes = Reminder.defaultMinutes
    /// Hält den Schalter an, solange die Berechtigungsfrage offen ist.
    @State private var requesting = false
    @State private var denied = false

    var body: some View {
        Section {
            Toggle("Tägliche Erinnerung", isOn: Binding(
                get: { enabled || requesting },
                set: { isOn in
                    if isOn {
                        requesting = true
                        Task { await plan(minutes) }
                    } else {
                        denied = false
                        Reminder.disable()
                    }
                }
            ))
            // Berechtigung inzwischen entzogen: beim Anzeigen neu planen bzw. ausschalten.
            .task {
                if enabled { await plan(minutes) }
            }
            if enabled {
                DatePicker(
                    "Uhrzeit",
                    selection: Binding(
                        get: { Reminder.date(minutes: minutes) },
                        set: { date in
                            let new = Reminder.minutes(from: date)
                            minutes = new
                            Task { await plan(new) }
                        }
                    ),
                    displayedComponents: .hourAndMinute
                )
            }
            if denied, let url = URL(string: UIApplication.openSettingsURLString) {
                Link("iOS-Einstellungen öffnen", destination: url)
            }
        } header: {
            Text("Erinnerung")
        } footer: {
            if denied {
                Text("Mitteilungen sind für diese App ausgeschaltet. Erlaube sie in den iOS-Einstellungen.")
            } else {
                Text("Eine Mitteilung am Tag, zu deiner Uhrzeit.")
            }
        }
    }

    private func plan(_ minutes: Int) async {
        denied = !(await Reminder.enable(minutes: minutes, direction: direction))
        requesting = false
    }
}

// MARK: - Angebot auf der Ergebnisseite

/// Kleine Karte nach der ersten Lektion. Der Aufrufer merkt sich `shouldShow`
/// einmal beim Erscheinen (z. B. in einem `@State`) — sonst verschwindet die
/// Karte samt Bestätigung, sobald „gefragt" gesetzt ist.
struct ReminderOffer: View {
    var direction: CourseDirection = .french

    static var shouldShow: Bool {
        !UserDefaults.standard.bool(forKey: Reminder.askedKey)
            && !UserDefaults.standard.bool(forKey: Reminder.enabledKey)
    }

    private enum Phase { case asking, confirmed, denied, hidden }

    @AppStorage(Reminder.askedKey) private var asked = false
    @State private var phase = Phase.asking
    @State private var time = Reminder.date(minutes: Reminder.minutes())

    var body: some View {
        switch phase {
        case .asking:
            offer.card()
        case .confirmed:
            farewell("Alles klar, bis morgen!")
        case .denied:
            farewell("Kein Problem. Du findest die Erinnerung in den Einstellungen.")
        case .hidden:
            EmptyView()
        }
    }

    private var offer: some View {
        VStack(spacing: 12) {
            Text("Soll ich dich täglich erinnern?")
                .font(.headline)
                .multilineTextAlignment(.center)
            DatePicker("Uhrzeit", selection: $time, displayedComponents: .hourAndMinute)
            Button {
                accept()
            } label: {
                Text("Ja, gern")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.chunky())
            Button("Nein danke") {
                asked = true
                withAnimation { phase = .hidden }
            }
            .buttonStyle(.chunkyGhost())
        }
        .frame(maxWidth: .infinity)
    }

    private func farewell(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.headline)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .card()
            .task {
                try? await Task.sleep(for: .seconds(2.5))
                withAnimation { phase = .hidden }
            }
    }

    private func accept() {
        asked = true
        let minutes = Reminder.minutes(from: time)
        Task {
            let granted = await Reminder.enable(minutes: minutes, direction: direction)
            withAnimation { phase = granted ? .confirmed : .denied }
        }
    }
}
