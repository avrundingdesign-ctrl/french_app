import SwiftUI

// MARK: - 3D-Button

/// Comic-Button mit dunkler Unterkante, der beim Drücken einsinkt.
struct ChunkyButtonStyle: ButtonStyle {
    enum Kind { case filled, outlined, ghost }

    var color: Color = Theme.accent
    var kind: Kind = .filled
    var radius: CGFloat = Theme.tileRadius

    func makeBody(configuration: Configuration) -> some View {
        ChunkyButtonBody(configuration: configuration, color: color, kind: kind, radius: radius)
    }
}

private struct ChunkyButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let color: Color
    let kind: ChunkyButtonStyle.Kind
    let radius: CGFloat

    @Environment(\.isEnabled) private var isEnabled

    private var depth: CGFloat { kind == .ghost ? 0 : Theme.edgeDepth }

    private var face: Color {
        guard isEnabled else { return Theme.locked }
        switch kind {
        case .filled: return color
        case .outlined: return Theme.surface
        case .ghost: return .clear
        }
    }

    private var edge: Color {
        guard isEnabled else { return Theme.lockedEdge }
        switch kind {
        case .filled: return color.edge
        case .outlined: return Theme.surfaceEdge
        case .ghost: return .clear
        }
    }

    private var foreground: Color {
        guard isEnabled else { return Color.secondary }
        return kind == .filled ? .white : color
    }

    var body: some View {
        let pressed = configuration.isPressed && isEnabled
        configuration.label
            .fontWeight(.heavy)
            .foregroundStyle(foreground)
            .padding(.vertical, 9)
            .padding(.horizontal, 18)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous).fill(face)
                    if kind == .outlined {
                        RoundedRectangle(cornerRadius: radius, style: .continuous)
                            .strokeBorder(edge, lineWidth: 2)
                    }
                }
            }
            .offset(y: pressed ? depth : 0)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(edge)
                    .offset(y: depth)
            }
            .padding(.bottom, depth)
            .contentShape(Rectangle())
            .animation(.spring(response: 0.16, dampingFraction: 0.65), value: pressed)
            .onChange(of: configuration.isPressed) { _, isPressed in
                if isPressed && isEnabled {
                    Haptics.tap()
                    SoundFX.play(.tap)
                }
            }
    }
}

extension ButtonStyle where Self == ChunkyButtonStyle {
    /// Gefüllter Hauptbutton.
    static func chunky(_ color: Color = Theme.accent) -> ChunkyButtonStyle {
        ChunkyButtonStyle(color: color)
    }

    /// Heller Zweitbutton mit Kontur.
    static func chunkyOutlined(_ color: Color = Theme.accent) -> ChunkyButtonStyle {
        ChunkyButtonStyle(color: color, kind: .outlined)
    }

    /// Flacher Textbutton.
    static func chunkyGhost(_ color: Color = Theme.accent) -> ChunkyButtonStyle {
        ChunkyButtonStyle(color: color, kind: .ghost)
    }
}

// MARK: - Antwort-Kachel

enum TileState: Equatable {
    case idle, selected, correct, wrong, dimmed
}

/// Kachel für Antwortoptionen, Wortpaare und Wort-Chips.
struct OptionTileStyle: ButtonStyle {
    var state: TileState = .idle
    var radius: CGFloat = Theme.tileRadius
    var tint: Color = Theme.accent

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let colors = palette
        configuration.label
            .foregroundStyle(colors.text)
            .background {
                ZStack {
                    // Deckender Grund, sonst scheint die Unterkante durch die Tönung.
                    RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Theme.surface)
                    RoundedRectangle(cornerRadius: radius, style: .continuous).fill(colors.face)
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(colors.edge, lineWidth: 2)
                }
            }
            .offset(y: pressed ? Theme.edgeDepth - 1 : 0)
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(colors.edge)
                    .offset(y: Theme.edgeDepth - 1)
            }
            .padding(.bottom, Theme.edgeDepth - 1)
            .opacity(state == .dimmed ? 0.5 : 1)
            .contentShape(Rectangle())
            .animation(.spring(response: 0.16, dampingFraction: 0.65), value: pressed)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: state)
            .onChange(of: configuration.isPressed) { _, isPressed in
                if isPressed { Haptics.tap() }
            }
    }

    private var palette: (face: Color, edge: Color, text: Color) {
        switch state {
        case .idle, .dimmed:
            return (Theme.surface, Theme.surfaceEdge, Color.primary)
        case .selected:
            return (tint.opacity(0.14), tint, tint)
        case .correct:
            return (Theme.success.opacity(0.16), Theme.success, Theme.success.edge)
        case .wrong:
            return (Theme.danger.opacity(0.16), Theme.danger, Theme.danger.edge)
        }
    }
}

// MARK: - Fortschrittsbalken

/// Dicke Kapsel mit Glanzstreifen; der Füllstand federt.
struct ChunkyProgressBar: View {
    let value: Double
    var color: Color = Theme.accent
    var height: CGFloat = 16

    private var clamped: Double { max(0, min(1, value)) }

    var body: some View {
        GeometryReader { proxy in
            let width = max(height, proxy.size.width * clamped)
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.surfaceEdge.opacity(0.7))
                if clamped > 0 {
                    Capsule()
                        .fill(color)
                        .frame(width: width)
                        .overlay(alignment: .top) {
                            Capsule()
                                .fill(.white.opacity(0.35))
                                .frame(height: height * 0.28)
                                .padding(.horizontal, height * 0.4)
                                .padding(.top, height * 0.2)
                        }
                }
            }
            .animation(.spring(response: 0.5, dampingFraction: 0.72), value: clamped)
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityValue(Text("\(Int((clamped * 100).rounded())) %"))
    }
}

// MARK: - Kopfzeile der Übungs-Sessions

/// Schließen-Knopf, Fortschrittsbalken und Zähler — gemeinsam für alle Sessions.
struct SessionHeader<Trailing: View>: View {
    let progress: Double
    var counter: String?
    var color: Color = Theme.accent
    let onClose: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.body.weight(.heavy))
                    .foregroundStyle(.secondary)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Schließen")

            ChunkyProgressBar(value: progress, color: color)

            if let counter {
                Text(counter)
                    .font(.footnote.weight(.heavy).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            trailing()
        }
    }
}

extension SessionHeader where Trailing == EmptyView {
    init(progress: Double, counter: String? = nil, color: Color = Theme.accent, onClose: @escaping () -> Void) {
        self.init(progress: progress, counter: counter, color: color, onClose: onClose) { EmptyView() }
    }
}

// MARK: - Eingabefeld

/// Textfeld im Kachel-Look.
struct ChunkyFieldStyle: TextFieldStyle {
    var isFocused = false

    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(.vertical, 13)
            .padding(.horizontal, 14)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous).fill(Theme.surface)
                    RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                        .strokeBorder(isFocused ? Theme.accent : Theme.surfaceEdge, lineWidth: 2)
                }
            }
            .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

// MARK: - Icon-Plakette

/// Rundes 3D-Icon für Listenzeilen und Karten.
struct IconBadge: View {
    let systemName: String
    var color: Color = Theme.accent
    var size: CGFloat = 44

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(color, in: Circle())
            .background(color.edge, in: Circle().offset(y: 3))
            .padding(.bottom, 3)
    }
}

// MARK: - Flagge

/// Gezeichnete Flagge der Lernsprache — unabhängig vom Emoji-Font und im Comic-Stil.
struct FlagBadge: View {
    let direction: CourseDirection
    var height: CGFloat = 26

    private var stripes: [Color] {
        direction == .german
            ? [Color(red: 0.12, green: 0.12, blue: 0.14), Color(red: 0.87, green: 0.12, blue: 0.14), Color(red: 1.0, green: 0.80, blue: 0.10)]
            : [Color(red: 0.05, green: 0.30, blue: 0.70), .white, Color(red: 0.92, green: 0.18, blue: 0.22)]
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: height * 0.24, style: .continuous)
        Group {
            if direction == .german {
                VStack(spacing: 0) { ForEach(0..<3, id: \.self) { stripes[$0] } }
            } else {
                HStack(spacing: 0) { ForEach(0..<3, id: \.self) { stripes[$0] } }
            }
        }
        .frame(width: height * 1.45, height: height)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Theme.ink, lineWidth: 2) }
        .accessibilityHidden(true)
    }
}
