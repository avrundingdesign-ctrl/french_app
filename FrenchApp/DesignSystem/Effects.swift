import SwiftUI

// MARK: - Wackeln (falsche Antwort)

private struct ShakeEffect: GeometryEffect {
    var amount: CGFloat = 9
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(
            translationX: amount * sin(animatableData * .pi * 2 * 3),
            y: 0
        ))
    }
}

private struct ShakeModifier: ViewModifier {
    let trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content
                .modifier(ShakeEffect(animatableData: CGFloat(trigger)))
                .animation(.linear(duration: 0.42), value: trigger)
        }
    }
}

// MARK: - Pop (richtige Antwort, Auswahl)

private struct PopModifier<Trigger: Equatable>: ViewModifier {
    let trigger: Trigger
    var scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion {
            content
        } else {
            content.keyframeAnimator(initialValue: 1.0, trigger: trigger) { view, value in
                view.scaleEffect(value)
            } keyframes: { _ in
                SpringKeyframe(scale, duration: 0.13, spring: .snappy)
                SpringKeyframe(1.0, duration: 0.3, spring: .bouncy)
            }
        }
    }
}

// MARK: - Einflug beim Erscheinen

private struct BounceInModifier: ViewModifier {
    let delay: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown || reduceMotion ? 1 : 0.82)
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 14)
            .onAppear {
                guard !shown else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.68).delay(delay)) {
                    shown = true
                }
            }
    }
}

// MARK: - Dauerpuls (aktueller Halt, Hinweise)

private struct PulseModifier: ViewModifier {
    let active: Bool
    var scale: CGFloat
    @State private var grown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(active && grown && !reduceMotion ? scale : 1)
            .onAppear {
                guard active else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    grown = true
                }
            }
    }
}

extension View {
    /// Wackelt einmal, sobald sich `trigger` erhöht.
    func shake(trigger: Int) -> some View {
        modifier(ShakeModifier(trigger: trigger))
    }

    /// Kurzes Aufploppen, sobald sich `trigger` ändert.
    func pop<T: Equatable>(trigger: T, scale: CGFloat = 1.14) -> some View {
        modifier(PopModifier(trigger: trigger, scale: scale))
    }

    /// Federt beim Erscheinen herein; `delay` staffelt mehrere Elemente.
    func bounceIn(delay: Double = 0) -> some View {
        modifier(BounceInModifier(delay: delay))
    }

    /// Sanftes Dauer-Pulsieren.
    func pulse(active: Bool = true, scale: CGFloat = 1.08) -> some View {
        modifier(PulseModifier(active: active, scale: scale))
    }
}

// MARK: - Konfetti

/// Konfetti-Regen von oben. Startet neu, sobald sich `trigger` ändert;
/// bei `trigger == 0` bleibt die Fläche leer.
struct ConfettiView: View {
    let trigger: Int
    var count = 90
    var duration = 3.2

    @State private var start: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let colors: [Color] = [
        Theme.accent, Theme.success, Theme.sun, Theme.fox, Theme.danger,
        Color(red: 0.62, green: 0.42, blue: 0.95),
    ]

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { timeline in
            Canvas { context, size in
                guard let start else { return }
                let elapsed = timeline.date.timeIntervalSince(start)
                guard elapsed < duration else { return }
                draw(in: &context, size: size, time: elapsed)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger, initial: true) { _, value in
            guard value > 0, !reduceMotion else { return }
            start = .now
            DispatchQueue.main.asyncAfter(deadline: .now() + duration) {
                if let started = start, Date.now.timeIntervalSince(started) >= duration - 0.05 {
                    start = nil
                }
            }
        }
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time: Double) {
        var generator = SeededGenerator(seed: UInt64(truncatingIfNeeded: trigger &* 7919 &+ 13))
        let fade = max(0, min(1, (duration - time) / 0.6))

        for index in 0..<count {
            let x0 = Double.random(in: 0...1, using: &generator)
            let drift = Double.random(in: -60...60, using: &generator)
            let speed = Double.random(in: 180...380, using: &generator)
            let delay = Double.random(in: 0...0.5, using: &generator)
            let spin = Double.random(in: 2...9, using: &generator)
            let wobble = Double.random(in: 2...5, using: &generator)
            let width = Double.random(in: 6...11, using: &generator)
            let height = Double.random(in: 9...16, using: &generator)

            let t = time - delay
            guard t > 0 else { continue }
            let x = x0 * size.width + drift * t + sin(t * wobble) * 14
            let y = -20 + speed * t + 90 * t * t
            guard y < size.height + 20 else { continue }

            var piece = context
            piece.opacity = fade
            piece.translateBy(x: x, y: y)
            piece.rotate(by: .radians(t * spin))
            // Flaches Kippen simuliert das Trudeln im Fallen.
            let squash = abs(cos(t * spin * 0.8))
            let rect = CGRect(x: -width / 2, y: -height * squash / 2, width: width, height: max(2, height * squash))
            let color = Self.colors[index % Self.colors.count]
            if index % 3 == 0 {
                piece.fill(Path(ellipseIn: rect), with: .color(color))
            } else {
                piece.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
            }
        }
    }
}

/// Deterministischer Zufallsgenerator (SplitMix64) — gleiche Saat, gleiches Bild.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed &+ 0x9E37_79B9_7F4A_7C15
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

// MARK: - Filou als Blickfang

/// Filou groß über Abschluss- und Leer-Zuständen. Mit `celebrate` jubelt er,
/// es regnet Konfetti und die Fanfare spielt.
struct FoxHero: View {
    var celebrate = false
    var mood: FoxMood?
    var size: CGFloat = 130

    @State private var confetti = 0

    var body: some View {
        FoxView(mood: mood ?? (celebrate ? .cheer : .idle), size: size)
            .bounceIn()
            .background {
                // Konfetti über den ganzen Bildschirm, ohne das Layout zu verschieben.
                ConfettiView(trigger: confetti)
                    .frame(width: 440, height: 900)
            }
            .onAppear {
                guard celebrate else { return }
                confetti += 1
                SoundFX.play(.complete)
                Haptics.celebrate()
            }
    }
}

/// Praline im rosa Auto — Abschluss einer Grammatik-Station.
struct PigHero: View {
    var celebrate = false
    var size: CGFloat = 200

    @State private var confetti = 0

    var body: some View {
        FoxCarView(
            mood: celebrate ? .cheer : .thinking,
            isDriving: celebrate,
            bodyColor: RaceColors.pigCar,
            driver: .praline,
            size: size
        )
        .bounceIn()
        .background {
            ConfettiView(trigger: confetti)
                .frame(width: 440, height: 900)
        }
        .onAppear {
            guard celebrate else { return }
            confetti += 1
            SoundFX.play(.complete)
            Haptics.celebrate()
        }
    }
}

/// Wagenfarben im Rennen Filou gegen Praline.
enum RaceColors {
    static let foxCar = Color(red: 0.16, green: 0.74, blue: 0.76)
    static let pigCar = Color(red: 0.98, green: 0.80, blue: 0.30)
}

extension View {
    /// Comic-Fläche mit Kontur und Unterkante als Hintergrund.
    func panelBackground(radius: CGFloat = Theme.tileRadius) -> some View {
        background(ComicPanel(radius: radius))
            .padding(.bottom, Theme.edgeDepth - 1)
    }

    /// Listen und Formulare auf den warmen Seitenhintergrund setzen.
    func themedList() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.background)
    }
}
