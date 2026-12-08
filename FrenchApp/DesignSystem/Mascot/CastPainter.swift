import SwiftUI

/// Die Besetzung: Filou und seine Freunde. Sie stellen in den Übungen die
/// Aufgaben und reagieren auf die Antwort.
enum CastMember: CaseIterable {
    /// Der Fuchs mit dem roten Schal — Hauptfigur.
    case filou
    /// Katze mit Béret und Ringelshirt.
    case mimi
    /// Bär mit Kochmütze, Bäcker von Beruf.
    case gaston
    /// Eule mit Brille — erklärt Grammatik.
    case plume
    /// Rosa Schweinchen mit Schleife — fährt auf der Grammatik-Straße gegen Filou.
    case praline

    /// Wer in den Lektions-Übungen die Aufgaben stellt. Bewusst feste Liste: Neue
    /// Figuren verschieben so nicht, wer bei welcher Aufgabe zu sehen ist.
    static let exerciseCast: [CastMember] = [.filou, .mimi, .gaston, .plume]

    /// Wählt reproduzierbar eine Figur zu einem Text: dieselbe Aufgabe zeigt
    /// immer dieselbe Figur, über eine Lektion hinweg wechseln sie sich ab.
    static func pick(for seed: String) -> CastMember {
        var hash: UInt32 = 2_166_136_261
        for scalar in seed.unicodeScalars {
            hash = (hash ^ scalar.value) &* 16_777_619
        }
        return exerciseCast[Int(hash % UInt32(exerciseCast.count))]
    }

    var name: String {
        switch self {
        case .filou: return "Filou"
        case .mimi: return "Mimi"
        case .gaston: return "Gaston"
        case .plume: return "Plume"
        case .praline: return "Praline"
        }
    }
}

/// Zeichnet die Figuren der Besetzung als Büste (gleiches Feld wie Filou: 120 × 140).
/// Augen, Mund und Stimmungen teilen sich alle Figuren mit `FoxPainter`.
enum CastPainter {
    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r, green: g, blue: b)
    }

    private struct Look {
        var fur: Color
        var paw: Color
    }

    private static func look(_ member: CastMember) -> Look {
        switch member {
        case .filou: return Look(fur: FoxPalette.fur, paw: FoxPalette.cream)
        case .mimi: return Look(fur: rgb(0.76, 0.78, 0.88), paw: .white)
        case .gaston: return Look(fur: rgb(0.74, 0.52, 0.33), paw: rgb(0.98, 0.90, 0.76))
        case .plume: return Look(fur: rgb(0.57, 0.45, 0.87), paw: rgb(0.43, 0.32, 0.72))
        case .praline: return Look(fur: pigPink, paw: pigShade)
        }
    }

    private static let navy = rgb(0.17, 0.25, 0.52)
    static let pigPink = rgb(1.00, 0.72, 0.78)
    static let pigShade = rgb(0.93, 0.52, 0.62)
    /// Halstuch/Schleife von Praline (passt zu `Theme.grammar`).
    static let pigBow = rgb(0.80, 0.24, 0.55)
    private static let pink = rgb(1.00, 0.70, 0.75)
    private static let cream = FoxPalette.cream

    static func drawBust(
        _ context: GraphicsContext,
        member: CastMember,
        mood: FoxMood,
        time: Double,
        animated: Bool = true
    ) {
        guard member != .filou else {
            FoxPainter.drawBust(context, mood: mood, time: time, animated: animated)
            return
        }
        let t = animated ? time : 0
        let look = look(member)
        var ctx = context
        // Etwas mehr Luft nach oben als bei Filou — für Mütze und Béret.
        ctx.translateBy(x: 0, y: 12 + FoxPainter.bustBob(mood: mood, time: t))

        if mood == .cheer {
            let lift = abs(sin(t * 6)) * 4
            FoxPainter.arm(ctx, from: CGPoint(x: 36, y: 108), to: CGPoint(x: 13, y: 86 - lift), color: look.fur, paw: look.paw)
            FoxPainter.arm(ctx, from: CGPoint(x: 84, y: 108), to: CGPoint(x: 107, y: 86 - lift), color: look.fur, paw: look.paw)
        }

        // Oberkörper (gleiche Form wie bei Filou)
        var body = Path()
        body.move(to: CGPoint(x: 38, y: 96))
        body.addLine(to: CGPoint(x: 82, y: 96))
        body.addCurve(to: CGPoint(x: 93, y: 134), control1: CGPoint(x: 88, y: 104), control2: CGPoint(x: 93, y: 118))
        body.addLine(to: CGPoint(x: 27, y: 134))
        body.addCurve(to: CGPoint(x: 38, y: 96), control1: CGPoint(x: 27, y: 118), control2: CGPoint(x: 32, y: 104))
        body.closeSubpath()

        var inside = ctx
        inside.clip(to: body)
        switch member {
        case .mimi:
            // Ringelshirt
            ctx.fill(body, with: .color(.white))
            for y in stride(from: CGFloat(104), to: 136, by: 10) {
                inside.fill(Path(CGRect(x: 20, y: y, width: 80, height: 5)), with: .color(navy))
            }
        case .gaston:
            ctx.fill(body, with: .color(look.fur))
            // Bäckerschürze
            let apron = Path(roundedRect: CGRect(x: 40, y: 108, width: 40, height: 40), cornerRadius: 7)
            inside.fill(apron, with: .color(.white))
            inside.stroke(apron, with: .color(FoxPalette.ink), lineWidth: 2.2)
            inside.fill(Path(roundedRect: CGRect(x: 52, y: 118, width: 16, height: 11), cornerRadius: 3),
                        with: .color(rgb(0.86, 0.90, 0.96)))
        case .plume:
            ctx.fill(body, with: .color(look.fur))
            inside.fill(FoxPainter.ellipse(60, 128, 17, 21), with: .color(cream))
            // Federzeichnung auf dem Bauch
            for (x, y) in [(52, 116), (68, 116), (60, 124)] as [(CGFloat, CGFloat)] {
                var feather = Path()
                feather.move(to: CGPoint(x: x - 4, y: y))
                feather.addLine(to: CGPoint(x: x, y: y + 4))
                feather.addLine(to: CGPoint(x: x + 4, y: y))
                FoxPainter.line(inside, feather, width: 2, color: rgb(0.86, 0.74, 0.56))
            }
        case .praline:
            ctx.fill(body, with: .color(look.fur))
            inside.fill(FoxPainter.ellipse(60, 130, 18, 20), with: .color(rgb(1.0, 0.84, 0.87)))
        case .filou:
            break
        }
        FoxPainter.line(ctx, body, width: 3)

        // Halstuch bzw. Fliege
        switch member {
        case .mimi, .gaston:
            var band = Path()
            band.move(to: CGPoint(x: 33, y: 92))
            band.addCurve(to: CGPoint(x: 87, y: 92), control1: CGPoint(x: 46, y: 98), control2: CGPoint(x: 74, y: 98))
            band.addQuadCurve(to: CGPoint(x: 87, y: 100), control: CGPoint(x: 90, y: 96))
            band.addCurve(to: CGPoint(x: 33, y: 100), control1: CGPoint(x: 74, y: 107), control2: CGPoint(x: 46, y: 107))
            band.addQuadCurve(to: CGPoint(x: 33, y: 92), control: CGPoint(x: 30, y: 96))
            band.closeSubpath()
            let color = member == .mimi ? FoxPalette.scarf : rgb(0.22, 0.56, 0.94)
            FoxPainter.inked(ctx, band, fill: color, line: 2.6)
        case .praline:
            // Gepunktetes Halstuch
            var band = Path()
            band.move(to: CGPoint(x: 33, y: 92))
            band.addCurve(to: CGPoint(x: 87, y: 92), control1: CGPoint(x: 46, y: 98), control2: CGPoint(x: 74, y: 98))
            band.addQuadCurve(to: CGPoint(x: 87, y: 100), control: CGPoint(x: 90, y: 96))
            band.addCurve(to: CGPoint(x: 33, y: 100), control1: CGPoint(x: 74, y: 107), control2: CGPoint(x: 46, y: 107))
            band.addQuadCurve(to: CGPoint(x: 33, y: 92), control: CGPoint(x: 30, y: 96))
            band.closeSubpath()
            FoxPainter.inked(ctx, band, fill: pigBow, line: 2.6)
            var dots = ctx
            dots.clip(to: band)
            for x in stride(from: CGFloat(38), through: 84, by: 9) {
                dots.fill(FoxPainter.ellipse(x, 97 + (x.truncatingRemainder(dividingBy: 18) == 2 ? 2 : -1), 1.8, 1.8), with: .color(.white))
            }
        case .plume, .filou:
            break
        }

        var head = ctx
        head.translateBy(x: 10, y: 0)
        drawHead(head, member: member, mood: mood, time: t)

        switch member {
        case .mimi:
            // Knoten des Halstuchs
            var knot = Path()
            knot.move(to: CGPoint(x: 60, y: 100))
            knot.addLine(to: CGPoint(x: 52, y: 112))
            knot.addLine(to: CGPoint(x: 60, y: 108))
            knot.addLine(to: CGPoint(x: 68, y: 112))
            knot.closeSubpath()
            FoxPainter.inked(ctx, knot, fill: FoxPalette.scarfShade, line: 2.2)
        case .plume:
            // Fliege
            let yellow = rgb(1.0, 0.80, 0.22)
            for mirrored in [false, true] {
                var wing = Path()
                let dx: CGFloat = mirrored ? 1 : -1
                wing.move(to: CGPoint(x: 60, y: 101))
                wing.addLine(to: CGPoint(x: 60 + dx * 13, y: 95))
                wing.addLine(to: CGPoint(x: 60 + dx * 13, y: 107))
                wing.closeSubpath()
                FoxPainter.inked(ctx, wing, fill: yellow, line: 2.2)
            }
            FoxPainter.inked(ctx, FoxPainter.ellipse(60, 101, 3.5, 3.5), fill: yellow, line: 2)
        case .gaston, .filou, .praline:
            break
        }

        switch mood {
        case .wave:
            let angle = -1.05 + 0.34 * sin(t * 7)
            let from = CGPoint(x: 86, y: 112)
            FoxPainter.arm(
                ctx, from: from,
                to: CGPoint(x: from.x + 27 * cos(angle), y: from.y + 27 * sin(angle)),
                color: look.fur, paw: look.paw
            )
        case .thinking:
            FoxPainter.arm(ctx, from: CGPoint(x: 86, y: 118), to: CGPoint(x: 72, y: 98), color: look.fur, paw: look.paw)
        default:
            break
        }
    }

    /// Kopf einer Figur im 100×100-Feld (wie `FoxPainter.drawHead`) — auch fürs Auto.
    static func drawHead(_ ctx: GraphicsContext, member: CastMember, mood: FoxMood, time: Double) {
        let look = look(member)
        switch member {
        case .filou: FoxPainter.drawHead(ctx, mood: mood, time: time)
        case .mimi: drawCat(ctx, mood: mood, time: time, look: look)
        case .gaston: drawBear(ctx, mood: mood, time: time, look: look)
        case .plume: drawOwl(ctx, mood: mood, time: time, look: look)
        case .praline: drawPig(ctx, mood: mood, time: time, look: look)
        }
    }

    // MARK: - Gemeinsame Gesichtsteile

    private static func blush(_ ctx: GraphicsContext, mood: FoxMood) {
        let cheerful = mood == .happy || mood == .cheer || mood == .wave
        var blushCtx = ctx
        blushCtx.opacity = cheerful ? 0.75 : 0.4
        blushCtx.fill(FoxPainter.ellipse(19, 67, 6, 3.4), with: .color(FoxPalette.blush))
        blushCtx.fill(FoxPainter.ellipse(81, 67, 6, 3.4), with: .color(FoxPalette.blush))
    }

    private static func sweat(_ ctx: GraphicsContext, mood: FoxMood) {
        guard mood == .oops else { return }
        var drop = Path()
        drop.move(to: CGPoint(x: 90, y: 22))
        drop.addQuadCurve(to: CGPoint(x: 90, y: 35), control: CGPoint(x: 97, y: 32))
        drop.addQuadCurve(to: CGPoint(x: 90, y: 22), control: CGPoint(x: 83, y: 32))
        FoxPainter.inked(ctx, drop, fill: FoxPalette.sweat, line: 1.8)
    }

    // MARK: - Mimi (Katze)

    private static func drawCat(_ ctx: GraphicsContext, mood: FoxMood, time: Double, look: Look) {
        for mirrored in [false, true] {
            var ear = Path()
            ear.move(to: FoxPainter.p(9, 46, mirrored))
            ear.addLine(to: FoxPainter.p(13, 9, mirrored))
            ear.addLine(to: FoxPainter.p(43, 26, mirrored))
            ear.closeSubpath()
            FoxPainter.inked(ctx, ear, fill: look.fur)
            var inner = Path()
            inner.move(to: FoxPainter.p(16, 37, mirrored))
            inner.addLine(to: FoxPainter.p(18, 18, mirrored))
            inner.addLine(to: FoxPainter.p(33, 27, mirrored))
            inner.closeSubpath()
            ctx.fill(inner, with: .color(pink))
        }

        let head = FoxPainter.ellipse(50, 58, 45, 35)
        ctx.fill(head, with: .color(look.fur))
        var inside = ctx
        inside.clip(to: head)
        inside.fill(FoxPainter.ellipse(50, 81, 23, 15), with: .color(.white))
        FoxPainter.line(ctx, head, width: 3)

        // Schnurrhaare
        for mirrored in [false, true] {
            for (y1, y2) in [(73, 70), (78, 80)] as [(CGFloat, CGFloat)] {
                var whisker = Path()
                whisker.move(to: FoxPainter.p(15, y1, mirrored))
                whisker.addLine(to: FoxPainter.p(0, y2, mirrored))
                FoxPainter.line(ctx, whisker, width: 1.8)
            }
        }

        blush(ctx, mood: mood)
        FoxPainter.drawEyes(ctx, mood: mood, time: time)

        // Rosa Nase
        var nose = Path()
        nose.move(to: CGPoint(x: 45, y: 70))
        nose.addLine(to: CGPoint(x: 55, y: 70))
        nose.addLine(to: CGPoint(x: 50, y: 76))
        nose.closeSubpath()
        FoxPainter.inked(ctx, nose, fill: rgb(1.0, 0.56, 0.64), line: 2)
        FoxPainter.drawMouth(ctx, mood: mood, time: time)

        // Béret, keck zur Seite geschoben
        var beret = ctx
        beret.translateBy(x: 44, y: 23)
        beret.rotate(by: .degrees(-9))
        var stem = Path()
        stem.move(to: CGPoint(x: 1, y: -9))
        stem.addLine(to: CGPoint(x: 3, y: -15))
        FoxPainter.line(beret, stem, width: 3)
        FoxPainter.inked(beret, Path(ellipseIn: CGRect(x: -29, y: -10, width: 58, height: 21)), fill: navy)
        beret.fill(Path(ellipseIn: CGRect(x: -18, y: -7, width: 18, height: 5)), with: .color(.white.opacity(0.22)))

        sweat(ctx, mood: mood)
    }

    // MARK: - Gaston (Bär)

    private static func drawBear(_ ctx: GraphicsContext, mood: FoxMood, time: Double, look: Look) {
        for mirrored in [false, true] {
            let center = FoxPainter.p(15, 33, mirrored)
            FoxPainter.inked(ctx, FoxPainter.ellipse(center.x, center.y, 13, 13), fill: look.fur)
            ctx.fill(FoxPainter.ellipse(center.x, center.y, 6.5, 6.5), with: .color(rgb(0.93, 0.76, 0.60)))
        }

        let head = FoxPainter.ellipse(50, 58, 45, 36)
        ctx.fill(head, with: .color(look.fur))
        var inside = ctx
        inside.clip(to: head)
        inside.fill(FoxPainter.ellipse(50, 80, 22, 16), with: .color(look.paw))
        FoxPainter.line(ctx, head, width: 3)

        blush(ctx, mood: mood)
        FoxPainter.drawEyes(ctx, mood: mood, time: time)
        ctx.fill(FoxPainter.ellipse(50, 71.5, 7.5, 5), with: .color(rgb(0.30, 0.19, 0.16)))
        ctx.fill(FoxPainter.ellipse(48, 70, 2.2, 1.2), with: .color(.white.opacity(0.5)))
        FoxPainter.drawMouth(ctx, mood: mood, time: time)

        // Kochmütze: erst die Wölkchen, dann das Band davor
        var puffs = Path()
        puffs.addPath(FoxPainter.ellipse(35, 13, 12, 12))
        puffs.addPath(FoxPainter.ellipse(50, 8, 13, 13))
        puffs.addPath(FoxPainter.ellipse(65, 13, 12, 12))
        ctx.stroke(puffs, with: .color(FoxPalette.ink), lineWidth: 5.5)
        ctx.fill(puffs, with: .color(.white))
        FoxPainter.inked(ctx, Path(roundedRect: CGRect(x: 28, y: 16, width: 44, height: 13), cornerRadius: 4),
                         fill: .white, line: 2.8)

        sweat(ctx, mood: mood)
    }

    // MARK: - Plume (Eule)

    private static func drawOwl(_ ctx: GraphicsContext, mood: FoxMood, time: Double, look: Look) {
        // Federohren
        for mirrored in [false, true] {
            var tuft = Path()
            tuft.move(to: FoxPainter.p(12, 40, mirrored))
            tuft.addLine(to: FoxPainter.p(8, 10, mirrored))
            tuft.addLine(to: FoxPainter.p(38, 24, mirrored))
            tuft.closeSubpath()
            FoxPainter.inked(ctx, tuft, fill: look.paw)
        }

        let head = FoxPainter.ellipse(50, 57, 45, 38)
        ctx.fill(head, with: .color(look.fur))
        var inside = ctx
        inside.clip(to: head)
        // Heller Gesichtsschleier
        inside.fill(FoxPainter.ellipse(32, 51, 21, 21), with: .color(cream))
        inside.fill(FoxPainter.ellipse(68, 51, 21, 21), with: .color(cream))
        inside.fill(FoxPainter.ellipse(50, 66, 14, 12), with: .color(cream))
        FoxPainter.line(ctx, head, width: 3)

        blush(ctx, mood: mood)
        FoxPainter.drawEyes(ctx, mood: mood, time: time)

        // Runde Brille
        var glasses = Path()
        glasses.addPath(FoxPainter.ellipse(33, 50, 15, 15))
        glasses.addPath(FoxPainter.ellipse(67, 50, 15, 15))
        glasses.move(to: CGPoint(x: 48, y: 49))
        glasses.addLine(to: CGPoint(x: 52, y: 49))
        glasses.move(to: CGPoint(x: 18, y: 48))
        glasses.addLine(to: CGPoint(x: 8, y: 44))
        glasses.move(to: CGPoint(x: 82, y: 48))
        glasses.addLine(to: CGPoint(x: 92, y: 44))
        FoxPainter.line(ctx, glasses, width: 2.6)

        // Schnabel — beim Sprechen klappt die untere Hälfte auf
        let orange = rgb(1.0, 0.66, 0.18)
        if mood == .talking {
            let open = 4 * abs(sin(time * 9))
            var lower = Path()
            lower.move(to: CGPoint(x: 45, y: 68 + open))
            lower.addLine(to: CGPoint(x: 55, y: 68 + open))
            lower.addLine(to: CGPoint(x: 50, y: 76 + open))
            lower.closeSubpath()
            FoxPainter.inked(ctx, lower, fill: rgb(0.90, 0.50, 0.12), line: 2)
        }
        var beak = Path()
        beak.move(to: CGPoint(x: 43.5, y: 65))
        beak.addLine(to: CGPoint(x: 56.5, y: 65))
        beak.addLine(to: CGPoint(x: 50, y: 76))
        beak.closeSubpath()
        FoxPainter.inked(ctx, beak, fill: orange, line: 2.2)

        sweat(ctx, mood: mood)
    }

    // MARK: - Praline (Schweinchen)

    private static func drawPig(_ ctx: GraphicsContext, mood: FoxMood, time: Double, look: Look) {
        // Schlappohren: Spitze nach vorn geklappt
        for mirrored in [false, true] {
            var ear = Path()
            ear.move(to: FoxPainter.p(12, 40, mirrored))
            ear.addQuadCurve(to: FoxPainter.p(6, 8, mirrored), control: FoxPainter.p(2, 24, mirrored))
            ear.addQuadCurve(to: FoxPainter.p(40, 25, mirrored), control: FoxPainter.p(26, 10, mirrored))
            ear.closeSubpath()
            FoxPainter.inked(ctx, ear, fill: look.fur)
            var fold = Path()
            fold.move(to: FoxPainter.p(10, 14, mirrored))
            fold.addQuadCurve(to: FoxPainter.p(22, 26, mirrored), control: FoxPainter.p(12, 24, mirrored))
            fold.addLine(to: FoxPainter.p(26, 16, mirrored))
            fold.closeSubpath()
            FoxPainter.inked(ctx, fold, fill: look.paw, line: 2)
        }

        let head = FoxPainter.ellipse(50, 58, 45, 36)
        FoxPainter.inked(ctx, head, fill: look.fur)

        blush(ctx, mood: mood)
        FoxPainter.drawEyes(ctx, mood: mood, time: time)

        // Rüssel mit Nasenlöchern
        let snout = FoxPainter.ellipse(50, 67.5, 12, 8)
        FoxPainter.inked(ctx, snout, fill: rgb(1.0, 0.60, 0.70), line: 2.4)
        ctx.fill(FoxPainter.ellipse(45.5, 67.5, 2.2, 3.2), with: .color(rgb(0.55, 0.20, 0.30)))
        ctx.fill(FoxPainter.ellipse(54.5, 67.5, 2.2, 3.2), with: .color(rgb(0.55, 0.20, 0.30)))
        ctx.fill(FoxPainter.ellipse(46, 63, 4, 1.6), with: .color(.white.opacity(0.45)))
        FoxPainter.drawMouth(ctx, mood: mood, time: time)

        // Schleife oben rechts
        var bow = ctx
        bow.translateBy(x: 74, y: 24)
        bow.rotate(by: .degrees(14))
        for mirrored in [false, true] {
            let dx: CGFloat = mirrored ? 1 : -1
            var loop = Path()
            loop.move(to: CGPoint(x: 0, y: 0))
            loop.addQuadCurve(to: CGPoint(x: dx * 14, y: -8), control: CGPoint(x: dx * 6, y: -12))
            loop.addQuadCurve(to: CGPoint(x: dx * 13, y: 8), control: CGPoint(x: dx * 19, y: 0))
            loop.addQuadCurve(to: CGPoint(x: 0, y: 0), control: CGPoint(x: dx * 6, y: 10))
            loop.closeSubpath()
            FoxPainter.inked(bow, loop, fill: pigBow, line: 2.2)
        }
        FoxPainter.inked(bow, FoxPainter.ellipse(0, 0, 4, 4), fill: pigBow, line: 2)
        bow.fill(FoxPainter.ellipse(-8, -4, 2.5, 1.5), with: .color(.white.opacity(0.4)))

        sweat(ctx, mood: mood)
    }
}

/// Eine Figur der Besetzung als Büste.
struct CharacterView: View {
    var member: CastMember = .filou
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
                CastPainter.drawBust(
                    ctx,
                    member: member,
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

/// Nur der Kopf einer Figur, unbewegt — für kleine Abzeichen (Kopfleiste, Ziellinie, Pfeile).
struct CastHead: View {
    var member: CastMember
    var mood: FoxMood = .idle
    var size: CGFloat = 24

    var body: some View {
        Canvas { context, canvasSize in
            var ctx = context
            ctx.scaleBy(x: canvasSize.width / 100, y: canvasSize.height / 100)
            CastPainter.drawHead(ctx, member: member, mood: mood, time: 0)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
