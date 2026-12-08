import SwiftUI
import UIKit
import WidgetKit

/// Oberfläche des Vokabel-Quiz-Widgets. Liegt im geteilten Ordner, damit die
/// App sie in der Entwickler-Galerie (`--widget-gallery`) zeigen kann.
struct VocabQuizWidgetView: View {
    let snapshot: VocabQuizSnapshot?
    /// Nur für die Galerie in der App — im Widget kommt die Größe aus dem Environment.
    var familyOverride: WidgetFamily?

    @Environment(\.widgetFamily) private var environmentFamily

    private var family: WidgetFamily { familyOverride ?? environmentFamily }

    var body: some View {
        Group {
            if let snapshot {
                switch family {
                case .accessoryRectangular:
                    VocabQuizRectangularView(snapshot: snapshot)
                default:
                    VocabQuizSmallView(snapshot: snapshot)
                }
            } else {
                Text("Öffne die App, um loszulegen.")
                    .font(.system(size: 13, weight: .semibold))
                    .multilineTextAlignment(.center)
            }
        }
        .fontDesign(.rounded)
        .widgetURL(VocabQuiz.deepLink)
        .containerBackground(for: .widget) {
            if family == .accessoryRectangular {
                Color.clear
            } else {
                VocabQuizPalette.background
            }
        }
    }
}

// MARK: - Sperrbildschirm (accessoryRectangular)

/// Kompakt: Wort oben, drei Antwortzeilen darunter. Der Sperrbildschirm
/// rendert einfarbig — der Zustand steckt daher in den Symbolen.
struct VocabQuizRectangularView: View {
    let snapshot: VocabQuizSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(snapshot.question.prompt)
                    .font(.system(size: 15, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .widgetAccentable()
                Spacer(minLength: 2)
                if let next = snapshot.nextQuestionDate {
                    HStack(spacing: 2) {
                        Image(systemName: "clock")
                        Text(next, style: .time)
                    }
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .layoutPriority(1)
                }
            }
            ForEach(Array(snapshot.question.options.enumerated()), id: \.offset) { index, option in
                VocabQuizAnswerButton(snapshot: snapshot, index: index) {
                    row(option, mark: snapshot.mark(for: index))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func row(_ option: String, mark: VocabQuizOptionMark) -> some View {
        HStack(spacing: 4) {
            Image(systemName: mark.symbol)
                .font(.system(size: 11, weight: .bold))
                .frame(width: 13)
            Text(option)
                .font(.system(size: 13, weight: mark == .open ? .medium : .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
        }
        .opacity(mark == .faded ? 0.45 : 1)
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
    }
}

// MARK: - Home-Bildschirm / StandBy (systemSmall)

struct VocabQuizSmallView: View {
    let snapshot: VocabQuizSnapshot

    @Environment(\.widgetRenderingMode) private var renderingMode

    private var fullColor: Bool { renderingMode == .fullColor }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            header
            Text(snapshot.question.prompt)
                .font(.system(size: 20, weight: .heavy))
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .widgetAccentable()
            Spacer(minLength: 0)
            ForEach(Array(snapshot.question.options.enumerated()), id: \.offset) { index, option in
                VocabQuizAnswerButton(snapshot: snapshot, index: index) {
                    tile(option, mark: snapshot.mark(for: index))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var header: some View {
        HStack(spacing: 4) {
            if let next = snapshot.nextQuestionDate {
                Text("Nächste um \(next, style: .time)")
            } else {
                Text("Was heißt …?")
            }
            Spacer(minLength: 0)
            if snapshot.answeredCount > 0 {
                Text(verbatim: "✓ \(snapshot.correctCount)/\(snapshot.answeredCount)")
            }
        }
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(fullColor ? AnyShapeStyle(VocabQuizPalette.accent) : AnyShapeStyle(.secondary))
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }

    private func tile(_ option: String, mark: VocabQuizOptionMark) -> some View {
        HStack(spacing: 4) {
            Text(option)
                .font(.system(size: 13, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 0)
            if mark == .correct || mark == .wrongChoice {
                Image(systemName: mark == .correct ? "checkmark" : "xmark")
                    .font(.system(size: 11, weight: .heavy))
            }
        }
        .foregroundStyle(textStyle(mark))
        .padding(.horizontal, 9)
        .frame(height: 27)
        .background {
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(fillStyle(mark))
                .overlay {
                    if mark == .open {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(fullColor ? AnyShapeStyle(VocabQuizPalette.surfaceEdge) : AnyShapeStyle(.secondary), lineWidth: 1.5)
                    }
                }
        }
        .opacity(mark == .faded ? 0.5 : 1)
        .contentShape(Rectangle())
    }

    private func fillStyle(_ mark: VocabQuizOptionMark) -> AnyShapeStyle {
        guard fullColor else {
            return AnyShapeStyle(.primary.opacity(mark == .correct ? 0.35 : 0.1))
        }
        switch mark {
        case .correct: return AnyShapeStyle(VocabQuizPalette.success)
        case .wrongChoice: return AnyShapeStyle(VocabQuizPalette.danger)
        case .open, .faded: return AnyShapeStyle(VocabQuizPalette.surface)
        }
    }

    private func textStyle(_ mark: VocabQuizOptionMark) -> AnyShapeStyle {
        guard fullColor else { return AnyShapeStyle(.primary) }
        switch mark {
        case .correct, .wrongChoice: return AnyShapeStyle(Color.white)
        case .open, .faded: return AnyShapeStyle(.primary)
        }
    }
}

// MARK: - Bausteine

/// Antippbar, solange die Frage offen ist; danach nur noch Anzeige.
struct VocabQuizAnswerButton<Label: View>: View {
    let snapshot: VocabQuizSnapshot
    let index: Int
    @ViewBuilder let label: () -> Label

    var body: some View {
        if snapshot.isAnswered {
            label()
        } else {
            Button(intent: AnswerVocabQuizIntent(questionID: snapshot.question.id, choice: index)) {
                label()
            }
            .buttonStyle(.plain)
        }
    }
}

extension VocabQuizOptionMark {
    var symbol: String {
        switch self {
        case .open: return "circle"
        case .correct: return "checkmark.circle.fill"
        case .wrongChoice: return "xmark.circle.fill"
        case .faded: return "circle"
        }
    }
}

/// Farben wie `Theme` in der App (die Theme-Datei gehört nur zur App).
enum VocabQuizPalette {
    static let accent = dynamic(light: (0.16, 0.45, 0.96), dark: (0.36, 0.60, 1.00))
    static let success = dynamic(light: (0.14, 0.72, 0.47), dark: (0.24, 0.80, 0.55))
    static let danger = dynamic(light: (0.96, 0.33, 0.35), dark: (1.00, 0.44, 0.45))
    static let background = dynamic(light: (1.00, 0.97, 0.92), dark: (0.07, 0.09, 0.16))
    static let surface = dynamic(light: (1.00, 1.00, 1.00), dark: (0.13, 0.16, 0.27))
    static let surfaceEdge = dynamic(light: (0.89, 0.86, 0.80), dark: (0.24, 0.28, 0.42))

    private static func dynamic(
        light: (CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat)
    ) -> Color {
        Color(UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }
}
