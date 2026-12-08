import SwiftUI
import UIKit

/// Farben und Grundbausteine des Comic-Looks.
///
/// Alle Farben sind dynamisch (Light/Dark) und im Code definiert, damit keine
/// Asset-Pflege nötig ist. Zu jeder kräftigen Farbe gibt es über `edge` eine
/// dunklere Variante für die 3D-Unterkante von Buttons und Karten.
enum Theme {
    // MARK: Markenfarben

    /// Kräftiges Blau — Primärfarbe (Erbe des Bleu de France).
    static let accent = dynamic(light: (0.16, 0.45, 0.96), dark: (0.36, 0.60, 1.00))
    /// Mint-Grün für „richtig" und „geschafft".
    static let success = dynamic(light: (0.14, 0.72, 0.47), dark: (0.24, 0.80, 0.55))
    /// Koralle für „falsch".
    static let danger = dynamic(light: (0.96, 0.33, 0.35), dark: (1.00, 0.44, 0.45))
    static let warning = dynamic(light: (0.98, 0.62, 0.07), dark: (1.00, 0.70, 0.20))
    /// Fuchs-Orange (Hauptfigur) und Sonnengelb (Sterne, Akzente).
    static let fox = dynamic(light: (1.00, 0.54, 0.20), dark: (1.00, 0.58, 0.26))
    /// Grammatik-Stationen und Praline, das Schweinchen auf der Grammatik-Straße.
    static let grammar = dynamic(light: (0.91, 0.33, 0.60), dark: (1.00, 0.48, 0.72))
    static let sun = dynamic(light: (1.00, 0.79, 0.20), dark: (1.00, 0.82, 0.30))

    // MARK: Flächen

    /// Seitenhintergrund: warme Creme bzw. Nachtblau.
    static let background = dynamic(light: (1.00, 0.97, 0.92), dark: (0.07, 0.09, 0.16))
    /// Karten und Kacheln.
    static let surface = dynamic(light: (1.00, 1.00, 1.00), dark: (0.13, 0.16, 0.27))
    /// Outline und Unterkante von Karten und Kacheln.
    static let surfaceEdge = dynamic(light: (0.89, 0.86, 0.80), dark: (0.24, 0.28, 0.42))
    /// Gesperrte, inaktive Elemente.
    static let locked = dynamic(light: (0.85, 0.84, 0.82), dark: (0.25, 0.28, 0.38))
    static let lockedEdge = dynamic(light: (0.72, 0.71, 0.69), dark: (0.17, 0.19, 0.27))
    /// Comic-Kontur (Figur, Straße, Schilder) — in beiden Modi dunkel.
    static let ink = Color(red: 0.13, green: 0.15, blue: 0.26)

    static func levelColor(_ level: CEFRLevel) -> Color {
        switch level {
        case .a1: return accent
        case .a2: return dynamic(light: (0.06, 0.68, 0.66), dark: (0.20, 0.78, 0.76))
        case .b1: return dynamic(light: (0.96, 0.50, 0.12), dark: (1.00, 0.58, 0.24))
        case .b2: return dynamic(light: (0.55, 0.36, 0.90), dark: (0.66, 0.50, 0.98))
        case .c1: return dynamic(light: (0.90, 0.24, 0.48), dark: (0.98, 0.40, 0.60))
        }
    }

    // MARK: Maße

    static let cardRadius: CGFloat = 20
    static let tileRadius: CGFloat = 16
    /// Höhe der 3D-Unterkante.
    static let edgeDepth: CGFloat = 4

    private static func dynamic(
        light: (CGFloat, CGFloat, CGFloat),
        dark: (CGFloat, CGFloat, CGFloat)
    ) -> Color {
        Color(UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }

    /// Runde Schrift auch in den UIKit-Navigationstiteln.
    static func applyNavigationAppearance() {
        func rounded(_ style: UIFont.TextStyle, weight: UIFont.Weight) -> UIFont {
            let base = UIFont.preferredFont(forTextStyle: style)
            let descriptor = UIFont.systemFont(ofSize: base.pointSize, weight: weight)
                .fontDescriptor.withDesign(.rounded)
            return descriptor.map { UIFont(descriptor: $0, size: base.pointSize) } ?? base
        }
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: rounded(.largeTitle, weight: .heavy)]
        bar.titleTextAttributes = [.font: rounded(.headline, weight: .bold)]

        // Seitenpunkte (Onboarding) sichtbar auf hellem Grund.
        let dots = UIPageControl.appearance()
        dots.currentPageIndicatorTintColor = UIColor(accent)
        dots.pageIndicatorTintColor = UIColor(surfaceEdge)
    }
}

extension Color {
    /// Dunklere Variante für die 3D-Unterkante.
    var edge: Color {
        Color(UIColor { traits in
            UIColor(self).resolvedColor(with: traits).shaded(by: 0.78)
        })
    }
}

private extension UIColor {
    func shaded(by factor: CGFloat) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getHue(&h, saturation: &s, brightness: &b, alpha: &a) else { return self }
        return UIColor(hue: h, saturation: min(1, s * 1.08), brightness: b * factor, alpha: a)
    }
}

// MARK: - Wiederverwendbare Bausteine

struct LevelBadge: View {
    let level: CEFRLevel

    var body: some View {
        Text(level.rawValue)
            .font(.caption.weight(.heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Theme.levelColor(level), in: Capsule())
            .background(Theme.levelColor(level).edge, in: Capsule().offset(y: 2))
            .padding(.bottom, 2)
    }
}

struct ProgressRing: View {
    let progress: Double
    let color: Color
    var lineWidth: CGFloat = 8

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

/// Comic-Karte: weiße Fläche mit Kontur und harter Unterkante.
struct CardBackground: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(ComicPanel())
            .padding(.bottom, Theme.edgeDepth - 1)
    }
}

/// Fläche mit Kontur und Unterkante — Hintergrund für Karten, Zeilen, Popups.
struct ComicPanel: View {
    var fill: Color = Theme.surface
    var edge: Color = Theme.surfaceEdge
    var radius: CGFloat = Theme.cardRadius

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(edge)
                .offset(y: Theme.edgeDepth - 1)
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(fill)
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(edge, lineWidth: 2)
        }
    }
}

extension View {
    func card() -> some View {
        modifier(CardBackground())
    }

    /// Wie `card()`, aber mit eigenem Innenabstand (z. B. für Listenzeilen).
    func comicPanel(padding: CGFloat = 14) -> some View {
        modifier(CardBackground(padding: padding))
    }
}
