import SwiftUI

/// Hintergrund der Übungs-Screens: warmer Grund mit sanften Hügeln und Wolken —
/// die Landschaft der Straße klingt an, ohne von der Aufgabe abzulenken.
struct SessionBackdrop: View {
    var body: some View {
        Canvas { context, size in
            // Wolken über den Hügeln — unterhalb der Aufgabe, damit sie nichts überlagern
            for (x, y, scale) in [(0.80, 0.70, 1.0), (0.14, 0.77, 0.7)] as [(CGFloat, CGFloat, CGFloat)] {
                var cloud = context
                cloud.translateBy(x: size.width * x, y: size.height * y)
                cloud.scaleBy(x: scale, y: scale)
                var shape = Path()
                shape.addRoundedRect(in: CGRect(x: -44, y: -6, width: 88, height: 22), cornerSize: CGSize(width: 11, height: 11))
                shape.addEllipse(in: CGRect(x: -30, y: -22, width: 34, height: 34))
                shape.addEllipse(in: CGRect(x: -6, y: -32, width: 44, height: 44))
                cloud.fill(shape, with: .color(Theme.surface.opacity(0.75)))
            }

            // Zwei Hügel unten
            func hill(base: CGFloat, height: CGFloat, phase: CGFloat, color: Color) {
                var path = Path()
                path.move(to: CGPoint(x: 0, y: size.height))
                var x: CGFloat = 0
                while x <= size.width + 8 {
                    let y = size.height - base - height * (0.5 + 0.5 * sin(x / size.width * 2.6 + phase))
                    path.addLine(to: CGPoint(x: x, y: y))
                    x += 8
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
            hill(base: 70, height: 70, phase: 2.2, color: Theme.accent.opacity(0.07))
            hill(base: 20, height: 80, phase: 0.2, color: Theme.success.opacity(0.13))
        }
        .background(Theme.background)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
