import SwiftUI

/// Stimmungen der Hauptfigur „Filou".
enum FoxMood: CaseIterable {
    /// Ruhig, blinzelt gelegentlich.
    case idle
    /// Freut sich (richtige Antwort).
    case happy
    /// Ups (falsche Antwort).
    case oops
    /// Jubelt mit erhobenen Pfoten (Lektion geschafft).
    case cheer
    /// Überlegt, Pfote am Kinn.
    case thinking
    /// Winkt (Begrüßung).
    case wave
    /// Spricht (Mund bewegt sich).
    case talking
}

/// Feste Farben der Figur — in Light und Dark gleich, damit Filou Filou bleibt.
enum FoxPalette {
    static let ink = Color(red: 0.13, green: 0.15, blue: 0.26)
    static let fur = Color(red: 1.00, green: 0.56, blue: 0.20)
    static let furShade = Color(red: 0.92, green: 0.43, blue: 0.13)
    static let cream = Color(red: 1.00, green: 0.96, blue: 0.89)
    static let ear = Color(red: 0.32, green: 0.21, blue: 0.25)
    static let scarf = Color(red: 0.93, green: 0.22, blue: 0.28)
    static let scarfShade = Color(red: 0.75, green: 0.14, blue: 0.21)
    static let blush = Color(red: 1.00, green: 0.60, blue: 0.55)
    static let mouth = Color(red: 0.48, green: 0.13, blue: 0.18)
    static let tongue = Color(red: 1.00, green: 0.54, blue: 0.57)
    static let sweat = Color(red: 0.56, green: 0.82, blue: 1.00)
}

/// Zeichnet Filou als Vektorgrafik in einen `GraphicsContext`.
///
/// Alles ist Code statt Bilddatei: Dadurch lässt sich jede Stimmung, das
/// Blinzeln und der flatternde Schal über die Zeit animieren, und die Figur
/// kann unverändert ins Auto gesetzt werden.
enum FoxPainter {
    // MARK: - Hilfen

    static func inked(_ ctx: GraphicsContext, _ path: Path, fill: Color, line: CGFloat = 3) {
        ctx.fill(path, with: .color(fill))
        ctx.stroke(
            path,
            with: .color(FoxPalette.ink),
            style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round)
        )
    }

    static func line(_ ctx: GraphicsContext, _ path: Path, width: CGFloat = 2.4, color: Color = FoxPalette.ink) {
        ctx.stroke(
            path,
            with: .color(color),
            style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        )
    }

    static func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2))
    }

    /// Spiegelt an der Kopfmitte (x = 50).
    static func p(_ x: CGFloat, _ y: CGFloat, _ mirrored: Bool) -> CGPoint {
        CGPoint(x: mirrored ? 100 - x : x, y: y)
    }

    static func isBlinking(_ time: Double) -> Bool {
        time.truncatingRemainder(dividingBy: 3.7) > 3.56
    }

    // MARK: - Kopf (100 × 100)

    /// Kopf mit Ohren in einem 100×100-Feld, Ursprung oben links.
    static func drawHead(_ ctx: GraphicsContext, mood: FoxMood, time: Double) {
        // Ohren
        for mirrored in [false, true] {
            var ear = Path()
            ear.move(to: p(15, 46, mirrored))
            ear.addLine(to: p(17, 5, mirrored))
            ear.addLine(to: p(49, 26, mirrored))
            ear.closeSubpath()
            inked(ctx, ear, fill: FoxPalette.fur)

            var inner = Path()
            inner.move(to: p(22, 36, mirrored))
            inner.addLine(to: p(22.5, 15, mirrored))
            inner.addLine(to: p(38, 26, mirrored))
            inner.closeSubpath()
            ctx.fill(inner, with: .color(FoxPalette.ear))
        }

        // Kopf: breites Schild mit spitzen Wangen
        var head = Path()
        head.move(to: CGPoint(x: 50, y: 20))
        head.addCurve(to: CGPoint(x: 88, y: 46), control1: CGPoint(x: 66, y: 18), control2: CGPoint(x: 82, y: 28))
        head.addCurve(to: CGPoint(x: 98, y: 64), control1: CGPoint(x: 91, y: 54), control2: CGPoint(x: 97, y: 58))
        head.addCurve(to: CGPoint(x: 50, y: 92), control1: CGPoint(x: 86, y: 74), control2: CGPoint(x: 66, y: 92))
        head.addCurve(to: CGPoint(x: 2, y: 64), control1: CGPoint(x: 34, y: 92), control2: CGPoint(x: 14, y: 74))
        head.addCurve(to: CGPoint(x: 12, y: 46), control1: CGPoint(x: 3, y: 58), control2: CGPoint(x: 9, y: 54))
        head.addCurve(to: CGPoint(x: 50, y: 20), control1: CGPoint(x: 18, y: 28), control2: CGPoint(x: 34, y: 18))
        head.closeSubpath()
        ctx.fill(head, with: .color(FoxPalette.fur))

        // Weiße Wangen-Maske
        var mask = Path()
        mask.move(to: CGPoint(x: 2, y: 64))
        mask.addCurve(to: CGPoint(x: 50, y: 92), control1: CGPoint(x: 14, y: 74), control2: CGPoint(x: 34, y: 92))
        mask.addCurve(to: CGPoint(x: 98, y: 64), control1: CGPoint(x: 66, y: 92), control2: CGPoint(x: 86, y: 74))
        mask.addCurve(to: CGPoint(x: 57, y: 71), control1: CGPoint(x: 86, y: 49), control2: CGPoint(x: 62, y: 52))
        mask.addQuadCurve(to: CGPoint(x: 43, y: 71), control: CGPoint(x: 50, y: 75))
        mask.addCurve(to: CGPoint(x: 2, y: 64), control1: CGPoint(x: 38, y: 52), control2: CGPoint(x: 14, y: 49))
        mask.closeSubpath()
        ctx.fill(mask, with: .color(FoxPalette.cream))

        line(ctx, head, width: 3)

        // Wangenröte
        let cheerful = mood == .happy || mood == .cheer || mood == .wave
        var blushCtx = ctx
        blushCtx.opacity = cheerful ? 0.75 : 0.35
        blushCtx.fill(ellipse(19, 67, 6, 3.4), with: .color(FoxPalette.blush))
        blushCtx.fill(ellipse(81, 67, 6, 3.4), with: .color(FoxPalette.blush))

        drawEyes(ctx, mood: mood, time: time)

        // Nase
        ctx.fill(ellipse(50, 72, 6.5, 4.4), with: .color(FoxPalette.ink))
        ctx.fill(ellipse(48, 70.6, 2, 1.1), with: .color(.white.opacity(0.55)))

        drawMouth(ctx, mood: mood, time: time)

        if mood == .oops {
            var drop = Path()
            drop.move(to: CGPoint(x: 87, y: 20))
            drop.addQuadCurve(to: CGPoint(x: 87, y: 33), control: CGPoint(x: 94, y: 30))
            drop.addQuadCurve(to: CGPoint(x: 87, y: 20), control: CGPoint(x: 80, y: 30))
            inked(ctx, drop, fill: FoxPalette.sweat, line: 1.8)
        }
    }

    static func drawEyes(_ ctx: GraphicsContext, mood: FoxMood, time: Double) {
        switch mood {
        case .happy, .cheer:
            // Geschlossene, lachende Augen
            for cx in [33.0, 67.0] {
                var arc = Path()
                arc.move(to: CGPoint(x: cx - 6, y: 53))
                arc.addQuadCurve(to: CGPoint(x: cx + 6, y: 53), control: CGPoint(x: cx, y: 44))
                line(ctx, arc, width: 3)
            }

        default:
            let blink = isBlinking(time) && mood != .oops
            let shift: CGPoint = mood == .thinking ? CGPoint(x: 1.6, y: -1.6) : .zero
            let rx: CGFloat = mood == .oops ? 5.6 : 5
            let ry: CGFloat = blink ? 0.9 : (mood == .oops ? 7.2 : 6.5)
            for cx in [33.0, 67.0] {
                ctx.fill(ellipse(cx + shift.x, 50 + shift.y, rx, ry), with: .color(FoxPalette.ink))
                if !blink {
                    ctx.fill(ellipse(cx + shift.x + 1.6, 47.6 + shift.y, 1.9, 1.9), with: .color(.white))
                }
            }

            if mood == .oops {
                for mirrored in [false, true] {
                    var brow = Path()
                    brow.move(to: p(25, 41, mirrored))
                    brow.addLine(to: p(38, 36.5, mirrored))
                    line(ctx, brow, width: 2.6)
                }
            } else if mood == .thinking {
                var raised = Path()
                raised.move(to: CGPoint(x: 61, y: 38))
                raised.addQuadCurve(to: CGPoint(x: 74, y: 38), control: CGPoint(x: 67.5, y: 33))
                line(ctx, raised, width: 2.6)
                var flat = Path()
                flat.move(to: CGPoint(x: 27, y: 41))
                flat.addLine(to: CGPoint(x: 39, y: 41))
                line(ctx, flat, width: 2.6)
            }
        }
    }

    static func drawMouth(_ ctx: GraphicsContext, mood: FoxMood, time: Double = 0) {
        switch mood {
        case .happy, .cheer, .wave:
            var mouth = Path()
            mouth.move(to: CGPoint(x: 41.5, y: 79.5))
            mouth.addLine(to: CGPoint(x: 58.5, y: 79.5))
            mouth.addCurve(
                to: CGPoint(x: 41.5, y: 79.5),
                control1: CGPoint(x: 58, y: 90.5),
                control2: CGPoint(x: 42, y: 90.5)
            )
            mouth.closeSubpath()
            ctx.fill(mouth, with: .color(FoxPalette.mouth))
            var clipped = ctx
            clipped.clip(to: mouth)
            clipped.fill(ellipse(50, 88.5, 6, 3.6), with: .color(FoxPalette.tongue))
            line(ctx, mouth, width: 2.2)

        case .talking:
            // Mund geht im Sprechtakt auf und zu.
            let open = 2.2 + 4.2 * abs(sin(time * 9))
            let mouth = ellipse(50, 83, 5.5, open)
            ctx.fill(mouth, with: .color(FoxPalette.mouth))
            line(ctx, mouth, width: 2.2)

        case .oops:
            var frown = Path()
            frown.move(to: CGPoint(x: 43.5, y: 84.5))
            frown.addQuadCurve(to: CGPoint(x: 56.5, y: 84.5), control: CGPoint(x: 50, y: 78.5))
            line(ctx, frown, width: 2.4)

        case .thinking:
            var flat = Path()
            flat.move(to: CGPoint(x: 45, y: 82.5))
            flat.addLine(to: CGPoint(x: 56, y: 81))
            line(ctx, flat, width: 2.4)

        case .idle:
            var smile = Path()
            smile.move(to: CGPoint(x: 50, y: 76.5))
            smile.addLine(to: CGPoint(x: 50, y: 80.5))
            smile.addQuadCurve(to: CGPoint(x: 43, y: 80), control: CGPoint(x: 46, y: 85))
            smile.move(to: CGPoint(x: 50, y: 80.5))
            smile.addQuadCurve(to: CGPoint(x: 57, y: 80), control: CGPoint(x: 54, y: 85))
            line(ctx, smile, width: 2.2)
        }
    }

    // MARK: - Büste (120 × 140)

    static let bustSize = CGSize(width: 120, height: 140)

    /// Auf-und-ab der Figur: Hüpfen beim Jubeln, Nicken beim Sprechen, sonst Atmen.
    static func bustBob(mood: FoxMood, time: Double) -> CGFloat {
        switch mood {
        case .cheer: return -abs(sin(time * 6)) * 5
        case .talking: return sin(time * 9) * 1.1
        default: return sin(time * 1.8) * 0.8
        }
    }

    /// Kopf, Schal, Oberkörper und Pfoten in einem 120×140-Feld.
    static func drawBust(_ context: GraphicsContext, mood: FoxMood, time: Double, animated: Bool = true) {
        let t = animated ? time : 0
        var ctx = context
        let bob: CGFloat = bustBob(mood: mood, time: t)
        ctx.translateBy(x: 0, y: 8 + bob)

        // Schal-Enden (hinter dem Körper)
        let sway = sin(t * 2.4) * 2.5
        var tail = Path()
        tail.move(to: CGPoint(x: 80, y: 103))
        tail.addQuadCurve(to: CGPoint(x: 91 + sway, y: 128), control: CGPoint(x: 82 + sway * 0.4, y: 116))
        tail.addLine(to: CGPoint(x: 96 + sway, y: 122))
        tail.addLine(to: CGPoint(x: 102 + sway, y: 125))
        tail.addQuadCurve(to: CGPoint(x: 90, y: 101), control: CGPoint(x: 96 + sway * 0.4, y: 112))
        tail.closeSubpath()

        // Jubel-Arme liegen hinter dem Körper
        if mood == .cheer {
            let lift = abs(sin(t * 6)) * 4
            arm(ctx, from: CGPoint(x: 36, y: 108), to: CGPoint(x: 13, y: 86 - lift))
            arm(ctx, from: CGPoint(x: 84, y: 108), to: CGPoint(x: 107, y: 86 - lift))
        }

        // Oberkörper
        var body = Path()
        body.move(to: CGPoint(x: 38, y: 96))
        body.addLine(to: CGPoint(x: 82, y: 96))
        body.addCurve(to: CGPoint(x: 93, y: 134), control1: CGPoint(x: 88, y: 104), control2: CGPoint(x: 93, y: 118))
        body.addLine(to: CGPoint(x: 27, y: 134))
        body.addCurve(to: CGPoint(x: 38, y: 96), control1: CGPoint(x: 27, y: 118), control2: CGPoint(x: 32, y: 104))
        body.closeSubpath()
        ctx.fill(body, with: .color(FoxPalette.fur))
        var belly = ctx
        belly.clip(to: body)
        belly.fill(ellipse(60, 128, 16, 19), with: .color(FoxPalette.cream))
        line(ctx, body, width: 3)

        inked(ctx, tail, fill: FoxPalette.scarfShade, line: 2.6)

        // Schal um den Hals
        var band = Path()
        band.move(to: CGPoint(x: 31, y: 90))
        band.addCurve(to: CGPoint(x: 89, y: 90), control1: CGPoint(x: 45, y: 97), control2: CGPoint(x: 75, y: 97))
        band.addQuadCurve(to: CGPoint(x: 89, y: 101), control: CGPoint(x: 93, y: 96))
        band.addCurve(to: CGPoint(x: 31, y: 101), control1: CGPoint(x: 75, y: 110), control2: CGPoint(x: 45, y: 110))
        band.addQuadCurve(to: CGPoint(x: 31, y: 90), control: CGPoint(x: 27, y: 96))
        band.closeSubpath()
        inked(ctx, band, fill: FoxPalette.scarf, line: 2.8)

        // Kopf
        var headCtx = ctx
        headCtx.translateBy(x: 10, y: 0)
        drawHead(headCtx, mood: mood, time: t)

        // Knoten
        inked(ctx, Path(roundedRect: CGRect(x: 78, y: 95, width: 13, height: 12), cornerRadius: 4.5),
              fill: FoxPalette.scarf, line: 2.6)

        switch mood {
        case .wave:
            let angle = -1.05 + 0.34 * sin(t * 7)
            let from = CGPoint(x: 86, y: 112)
            arm(ctx, from: from, to: CGPoint(x: from.x + 27 * cos(angle), y: from.y + 27 * sin(angle)))
        case .thinking:
            arm(ctx, from: CGPoint(x: 86, y: 118), to: CGPoint(x: 72, y: 98))
        default:
            break
        }
    }

    static func arm(
        _ ctx: GraphicsContext,
        from: CGPoint,
        to: CGPoint,
        color: Color = FoxPalette.fur,
        paw: Color = FoxPalette.cream
    ) {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        line(ctx, path, width: 13.5)
        line(ctx, path, width: 8.5, color: color)
        inked(ctx, ellipse(to.x, to.y, 6, 6), fill: paw, line: 2.5)
    }

    // MARK: - Auto (190 × 130)

    static let carSize = CGSize(width: 190, height: 130)
    /// Radradius in Zeichen-Einheiten — für die Raddrehung aus der Fahrstrecke.
    static let wheelRadius: CGFloat = 17

    /// Filou (oder eine andere Figur) im Cabrio, Seitenansicht mit Fahrtrichtung rechts.
    static func drawCar(
        _ context: GraphicsContext,
        mood: FoxMood,
        time: Double,
        wheelRotation: Double,
        isDriving: Bool,
        bodyColor: Color,
        driver: CastMember = .filou,
        animated: Bool = true
    ) {
        let t = animated ? time : 0
        let ctx = context

        // Schatten
        ctx.fill(ellipse(96, 119, 80, 5), with: .color(.black.opacity(0.16)))

        // Auspuffwölkchen
        if isDriving && animated {
            for index in 0..<3 {
                let phase = (t * 1.7 + Double(index) / 3).truncatingRemainder(dividingBy: 1)
                var puff = ctx
                puff.opacity = (1 - phase) * 0.8
                let cloud = ellipse(8 - phase * 30, 98 - phase * 12, 3.5 + phase * 7, 3.5 + phase * 7)
                puff.fill(cloud, with: .color(.white))
                puff.stroke(cloud, with: .color(FoxPalette.ink.opacity(0.5)), lineWidth: 1.4)
            }
        }

        // Karosserie und Fahrer federn beim Fahren
        var chassis = ctx
        chassis.translateBy(x: 0, y: isDriving ? sin(t * 15) * 0.9 : 0)

        // Schal weht nach hinten (nur Filou trägt einen)
        let end = isDriving
            ? CGPoint(x: 19, y: 50 + sin(t * 11) * 4)
            : CGPoint(x: 33, y: 60 + sin(t * 2.2) * 1.5)
        let mid = CGPoint(
            x: (58 + end.x) / 2,
            y: (62 + end.y) / 2 + (isDriving ? cos(t * 11) * 5 : 2)
        )
        var ribbon = Path()
        ribbon.move(to: CGPoint(x: 60, y: 58))
        ribbon.addQuadCurve(to: CGPoint(x: end.x, y: end.y - 4), control: CGPoint(x: mid.x, y: mid.y - 4))
        ribbon.addLine(to: CGPoint(x: end.x + 5, y: end.y))
        ribbon.addLine(to: CGPoint(x: end.x, y: end.y + 4))
        ribbon.addQuadCurve(to: CGPoint(x: 60, y: 65), control: CGPoint(x: mid.x, y: mid.y + 4))
        ribbon.closeSubpath()
        if driver == .filou {
            inked(chassis, ribbon, fill: FoxPalette.scarfShade, line: 2.4)
        }

        // Lenkrad
        var wheel = Path()
        wheel.move(to: CGPoint(x: 96, y: 52))
        wheel.addLine(to: CGPoint(x: 103, y: 65))
        line(chassis, wheel, width: 4)

        // Schal bzw. Halstuch um den Hals, dann der Kopf
        inked(
            chassis, ellipse(70, 63, 17, 6.5),
            fill: driver == .filou ? FoxPalette.scarf : CastPainter.pigBow,
            line: 2.4
        )
        var headCtx = chassis
        headCtx.translateBy(x: 40, y: 7)
        headCtx.scaleBy(x: 0.6, y: 0.6)
        CastPainter.drawHead(headCtx, member: driver, mood: mood, time: t)

        // Karosserie
        var body = Path()
        body.move(to: CGPoint(x: 24, y: 104))
        body.addQuadCurve(to: CGPoint(x: 13, y: 91), control: CGPoint(x: 13, y: 104))
        body.addCurve(to: CGPoint(x: 40, y: 66), control1: CGPoint(x: 13, y: 76), control2: CGPoint(x: 24, y: 66))
        body.addLine(to: CGPoint(x: 106, y: 66))
        body.addCurve(to: CGPoint(x: 159, y: 74), control1: CGPoint(x: 128, y: 66), control2: CGPoint(x: 147, y: 67))
        body.addCurve(to: CGPoint(x: 179, y: 93), control1: CGPoint(x: 171, y: 78), control2: CGPoint(x: 179, y: 84))
        body.addQuadCurve(to: CGPoint(x: 170, y: 104), control: CGPoint(x: 179, y: 104))
        body.closeSubpath()
        chassis.fill(body, with: .color(bodyColor))

        var inside = chassis
        inside.clip(to: body)
        // Zweifarbig: dunkler Schweller, heller Glanz auf der Haube
        inside.fill(Path(CGRect(x: 0, y: 92, width: 190, height: 20)), with: .color(bodyColor.edge))
        inside.fill(ellipse(132, 71, 22, 3), with: .color(.white.opacity(0.35)))
        // Radkästen
        inside.fill(ellipse(50, 101, 21.5, 21.5), with: .color(FoxPalette.ink))
        inside.fill(ellipse(142, 101, 21.5, 21.5), with: .color(FoxPalette.ink))
        line(chassis, body, width: 3)

        // Tür
        var door = Path()
        door.move(to: CGPoint(x: 68, y: 69))
        door.addLine(to: CGPoint(x: 68, y: 92))
        door.move(to: CGPoint(x: 110, y: 69))
        door.addLine(to: CGPoint(x: 110, y: 92))
        line(chassis, door, width: 2)
        var handle = Path()
        handle.move(to: CGPoint(x: 74, y: 77))
        handle.addLine(to: CGPoint(x: 82, y: 77))
        line(chassis, handle, width: 2.6)

        // Windschutzscheibe
        var glass = Path()
        glass.move(to: CGPoint(x: 106, y: 66))
        glass.addLine(to: CGPoint(x: 119, y: 41))
        glass.addLine(to: CGPoint(x: 124, y: 41))
        glass.addLine(to: CGPoint(x: 116, y: 66))
        glass.closeSubpath()
        inked(chassis, glass, fill: Color(red: 0.78, green: 0.93, blue: 1.0).opacity(0.85), line: 2.4)

        // Lichter
        inked(chassis, ellipse(174, 87, 4, 5.5), fill: Color(red: 1.0, green: 0.86, blue: 0.35), line: 2)
        inked(chassis, Path(roundedRect: CGRect(x: 11, y: 84, width: 5.5, height: 9), cornerRadius: 2),
              fill: FoxPalette.scarf, line: 2)

        // Räder
        for cx in [50.0, 142.0] {
            let tire = ellipse(cx, 101, wheelRadius, wheelRadius)
            inked(ctx, tire, fill: Color(red: 0.22, green: 0.23, blue: 0.33), line: 3)
            inked(ctx, ellipse(cx, 101, 8.5, 8.5), fill: Color(red: 0.94, green: 0.94, blue: 0.97), line: 2)
            var spokes = ctx
            spokes.translateBy(x: cx, y: 101)
            spokes.rotate(by: .radians(wheelRotation))
            var cross = Path()
            cross.move(to: CGPoint(x: -6.5, y: 0))
            cross.addLine(to: CGPoint(x: 6.5, y: 0))
            cross.move(to: CGPoint(x: 0, y: -6.5))
            cross.addLine(to: CGPoint(x: 0, y: 6.5))
            line(spokes, cross, width: 2)
            spokes.fill(ellipse(12.5, 0, 1.8, 1.8), with: .color(.white.opacity(0.75)))
        }
    }
}

// MARK: - Views

/// Filou als Büste.
struct FoxView: View {
    var mood: FoxMood = .idle
    /// Breite; die Höhe folgt dem Seitenverhältnis.
    var size: CGFloat = 120

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            Canvas { context, canvasSize in
                var ctx = context
                let scale = canvasSize.width / FoxPainter.bustSize.width
                ctx.scaleBy(x: scale, y: scale)
                FoxPainter.drawBust(
                    ctx,
                    mood: mood,
                    time: timeline.date.timeIntervalSinceReferenceDate,
                    animated: !reduceMotion
                )
            }
        }
        .frame(width: size, height: size * FoxPainter.bustSize.height / FoxPainter.bustSize.width)
        .pop(trigger: mood, scale: 1.08)
        .accessibilityHidden(true)
    }
}

/// Filou im Cabrio.
struct FoxCarView: View {
    var mood: FoxMood = .idle
    /// Raddrehung in Radiant (aus der gefahrenen Strecke).
    var wheelRotation: Double = 0
    var isDriving = false
    var bodyColor: Color = Color(red: 0.16, green: 0.74, blue: 0.76)
    var driver: CastMember = .filou
    /// Breite; die Höhe folgt dem Seitenverhältnis.
    var size: CGFloat = 150

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            Canvas { context, canvasSize in
                var ctx = context
                let scale = canvasSize.width / FoxPainter.carSize.width
                ctx.scaleBy(x: scale, y: scale)
                FoxPainter.drawCar(
                    ctx,
                    mood: mood,
                    time: timeline.date.timeIntervalSinceReferenceDate,
                    wheelRotation: wheelRotation,
                    isDriving: isDriving,
                    bodyColor: bodyColor,
                    driver: driver,
                    animated: !reduceMotion
                )
            }
        }
        .frame(width: size, height: size * FoxPainter.carSize.height / FoxPainter.carSize.width)
        .accessibilityHidden(true)
    }
}
