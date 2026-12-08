import SwiftUI

/// Kulissen-Objekte am Straßenrand — einfache Vektorformen mit Comic-Kontur.
enum SceneryProp {
    case roundTree, pine, cypress, palm, bush, flowers, lavender, sunflower, lamp, vines
    case townhouse, cafe, stoneHouse, chalet, timberHouse, sailboat, parasol
    case eiffel, mountain, lighthouse, castle, tvTower, columnGate, church

    /// Wahrzeichen stehen nur vereinzelt, damit sie besonders bleiben.
    var isLandmark: Bool {
        switch self {
        case .eiffel, .lighthouse, .castle, .tvTower, .columnGate, .church: return true
        default: return false
        }
    }
}

/// Farben und Objekte der Landschaft eines Niveaus.
struct SceneryTheme {
    let far: Color
    let ground: Color
    let farProps: [SceneryProp]
    let midProps: [SceneryProp]
    let nearProps: [SceneryProp]

    static func theme(for level: CEFRLevel, direction: CourseDirection) -> SceneryTheme {
        direction == .german ? german(level) : french(level)
    }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r, green: g, blue: b)
    }

    /// Frankreich: Paris → Provence → Alpen → Côte d'Azur → Loire.
    private static func french(_ level: CEFRLevel) -> SceneryTheme {
        switch level {
        case .a1:
            return SceneryTheme(
                far: rgb(0.74, 0.80, 0.90), ground: rgb(0.56, 0.82, 0.48),
                farProps: [.townhouse, .eiffel, .cafe, .townhouse],
                midProps: [.roundTree, .lamp, .bush],
                nearProps: [.roundTree, .flowers, .bush, .flowers]
            )
        case .a2:
            return SceneryTheme(
                far: rgb(0.76, 0.70, 0.92), ground: rgb(0.80, 0.84, 0.46),
                farProps: [.stoneHouse, .cypress, .cypress, .church],
                midProps: [.lavender, .cypress, .lavender],
                nearProps: [.lavender, .sunflower, .lavender, .cypress]
            )
        case .b1:
            return SceneryTheme(
                far: rgb(0.66, 0.78, 0.74), ground: rgb(0.48, 0.78, 0.52),
                farProps: [.mountain, .chalet, .mountain, .pine],
                midProps: [.pine, .bush, .pine],
                nearProps: [.pine, .flowers, .pine, .bush]
            )
        case .b2:
            return SceneryTheme(
                far: rgb(0.27, 0.66, 0.90), ground: rgb(0.97, 0.88, 0.62),
                farProps: [.sailboat, .lighthouse, .sailboat, .sailboat],
                midProps: [.palm, .parasol, .bush],
                nearProps: [.palm, .parasol, .palm, .flowers]
            )
        case .c1:
            return SceneryTheme(
                far: rgb(0.68, 0.84, 0.70), ground: rgb(0.62, 0.82, 0.46),
                farProps: [.roundTree, .castle, .roundTree, .stoneHouse],
                midProps: [.vines, .roundTree, .vines],
                nearProps: [.vines, .flowers, .roundTree, .vines]
            )
        }
    }

    /// Deutschland: Berlin → Schwarzwald → Alpen → Küste → Rheintal.
    private static func german(_ level: CEFRLevel) -> SceneryTheme {
        switch level {
        case .a1:
            return SceneryTheme(
                far: rgb(0.76, 0.80, 0.88), ground: rgb(0.56, 0.80, 0.50),
                farProps: [.townhouse, .tvTower, .townhouse, .columnGate],
                midProps: [.roundTree, .lamp, .bush],
                nearProps: [.roundTree, .flowers, .bush, .flowers]
            )
        case .a2:
            return SceneryTheme(
                far: rgb(0.42, 0.64, 0.52), ground: rgb(0.50, 0.78, 0.46),
                farProps: [.pine, .timberHouse, .pine, .pine],
                midProps: [.pine, .bush, .pine],
                nearProps: [.pine, .flowers, .bush, .pine]
            )
        case .b1:
            return SceneryTheme(
                far: rgb(0.66, 0.78, 0.76), ground: rgb(0.50, 0.80, 0.50),
                farProps: [.mountain, .church, .mountain, .chalet],
                midProps: [.pine, .bush, .roundTree],
                nearProps: [.flowers, .pine, .flowers, .bush]
            )
        case .b2:
            return SceneryTheme(
                far: rgb(0.34, 0.62, 0.84), ground: rgb(0.74, 0.84, 0.56),
                farProps: [.sailboat, .lighthouse, .sailboat, .sailboat],
                midProps: [.bush, .timberHouse, .bush],
                nearProps: [.flowers, .bush, .roundTree, .flowers]
            )
        case .c1:
            return SceneryTheme(
                far: rgb(0.66, 0.82, 0.70), ground: rgb(0.60, 0.80, 0.46),
                farProps: [.roundTree, .castle, .roundTree, .timberHouse],
                midProps: [.vines, .roundTree, .vines],
                nearProps: [.vines, .flowers, .roundTree, .vines]
            )
        }
    }
}

/// Zeichnet Landschaft und Straße eines Kartenabschnitts.
enum RoadPainter {
    private static let ink = FoxPalette.ink

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color {
        Color(red: r, green: g, blue: b)
    }

    // MARK: - Abschnitt

    struct Input {
        let chunk: Int
        let geometry: RoadGeometry
        let gates: [RoadGate]
        let finishSlot: Double
        let direction: CourseDirection
        /// Bis hierhin ist die Mittellinie gelb „gefahren".
        let paintedSlot: Double
        let night: Bool

        func level(atSlot slot: Double) -> CEFRLevel {
            var result = gates.first?.level ?? .a1
            for gate in gates where gate.slot - 0.5 <= slot {
                result = gate.level
            }
            return result
        }

        func theme(atSlot slot: Double) -> SceneryTheme {
            SceneryTheme.theme(for: level(atSlot: slot), direction: direction)
        }
    }

    static func drawChunk(_ context: GraphicsContext, size: CGSize, input: Input) {
        let geo = input.geometry
        let originX = CGFloat(input.chunk) * geo.chunkWidth
        let slots = geo.slotRange(chunk: input.chunk)
        var ctx = context
        // Ab hier in Karten-Koordinaten zeichnen.
        ctx.translateBy(x: -originX, y: 0)
        let minX = originX - 2
        let maxX = originX + size.width + 2

        // 1. Ferne Hügel
        var far = Path()
        far.move(to: CGPoint(x: minX, y: size.height))
        var gx = minX
        while gx <= maxX {
            far.addLine(to: CGPoint(x: gx, y: farY(gx, geo)))
            gx += 10
        }
        far.addLine(to: CGPoint(x: maxX, y: farY(maxX, geo)))
        far.addLine(to: CGPoint(x: maxX, y: size.height))
        far.closeSubpath()
        ctx.fill(far, with: blend(\.far, input: input, slots: slots, minX: originX, width: size.width))

        // 2. Objekte am Horizont
        let firstSlot = Int(slots.lowerBound.rounded(.down)) - 1
        let lastSlot = Int(slots.upperBound.rounded(.up)) + 1
        for k in firstSlot...lastSlot {
            for half in 0..<2 {
                var random = SeededGenerator(seed: UInt64(bitPattern: Int64(k &* 62 &+ half &* 31 &+ 7)))
                let jitter = Double.random(in: -0.13...0.13, using: &random)
                let pick = Int.random(in: 0..<1000, using: &random)
                let scale = CGFloat.random(in: 0.85...1.1, using: &random)
                let slot = Double(k) + 0.25 + Double(half) * 0.5 + jitter
                guard slot > -0.4, slot < input.finishSlot + 1.2, pick % 6 != 0 else { continue }
                let theme = input.theme(atSlot: slot)
                var prop = theme.farProps[pick % theme.farProps.count]
                // Wahrzeichen nur alle paar Plätze, dann aber sicher.
                let landmarkSpot = half == 0 && k % 6 == 2
                if landmarkSpot, let landmark = theme.farProps.first(where: \.isLandmark) {
                    prop = landmark
                } else if prop.isLandmark {
                    prop = theme.farProps.first { !$0.isLandmark } ?? prop
                }
                let x = geo.x(slot)
                let sinks: CGFloat = prop == .sailboat ? 22 : 5
                draw(prop, ctx, at: CGPoint(x: x, y: farY(x, geo) + sinks), scale: scale, variant: pick)
            }
        }

        // 3. Vordergrund-Fläche
        var ground = Path()
        ground.move(to: CGPoint(x: minX, y: size.height))
        gx = minX
        while gx <= maxX {
            ground.addLine(to: CGPoint(x: gx, y: groundY(gx, geo)))
            gx += 10
        }
        ground.addLine(to: CGPoint(x: maxX, y: groundY(maxX, geo)))
        ground.addLine(to: CGPoint(x: maxX, y: size.height))
        ground.closeSubpath()
        ctx.fill(ground, with: blend(\.ground, input: input, slots: slots, minX: originX, width: size.width))
        // Weiche Kante statt Kontur: ein schmaler dunklerer Streifen.
        ctx.stroke(ground, with: .color(.black.opacity(0.10)), lineWidth: 3)

        // 4. Objekte zwischen Horizont und Straße sowie im Vordergrund
        for k in firstSlot...lastSlot {
            var random = SeededGenerator(seed: UInt64(bitPattern: Int64(k &* 53 &+ 11)))
            let pickMid = Int.random(in: 0..<1000, using: &random)
            let pickNear = Int.random(in: 0..<1000, using: &random)
            let depthMid = CGFloat.random(in: 0...1, using: &random)
            let depthNear = CGFloat.random(in: 0...1, using: &random)
            let jitter = Double.random(in: -0.12...0.12, using: &random)
            let slot = Double(k) + 0.5 + jitter
            guard slot > -0.4, slot < input.finishSlot + 1.2 else { continue }
            let theme = input.theme(atSlot: slot)
            let x = geo.x(slot)
            let roadY = geo.point(slot).y

            let top = groundY(x, geo) + 20
            let bottom = roadY - 46
            if bottom - top > 8, pickMid % 4 != 0 {
                let prop = theme.midProps[pickMid % theme.midProps.count]
                let y = top + (bottom - top) * depthMid
                draw(prop, ctx, at: CGPoint(x: x, y: y), scale: 0.9 + depthMid * 0.2, variant: pickMid)
            }

            let nearTop = roadY + 62
            let nearBottom = size.height - 14
            if nearBottom - nearTop > 8 {
                let prop = theme.nearProps[pickNear % theme.nearProps.count]
                let y = nearTop + (nearBottom - nearTop) * depthNear * 0.6
                draw(prop, ctx, at: CGPoint(x: x, y: y), scale: 1.15 + depthNear * 0.3, variant: pickNear)
            }

            // Zweite Reihe ganz vorn, direkt unter den Halten (unterhalb ihrer Beschriftung).
            let frontX = geo.x(Double(k) + jitter * 1.5)
            let frontTop = geo.point(Double(k)).y + 120
            if nearBottom - frontTop > 8 {
                let prop = theme.nearProps[(pickNear / 7) % theme.nearProps.count]
                let y = frontTop + (nearBottom - frontTop) * (0.4 + depthMid * 0.6)
                draw(prop, ctx, at: CGPoint(x: frontX, y: y), scale: 1.35 + depthMid * 0.3, variant: pickMid)
            }
        }

        // 5. Nacht: Landschaft abdunkeln, die Straße bleibt gut lesbar.
        if input.night {
            var dim = ctx
            dim.clip(to: far)
            dim.fill(
                Path(CGRect(x: minX, y: 0, width: size.width + 4, height: size.height)),
                with: .color(rgb(0.04, 0.06, 0.18).opacity(0.5))
            )
        }

        drawRoad(ctx, input: input, slots: slots)
    }

    private static func farY(_ x: CGFloat, _ geo: RoadGeometry) -> CGFloat {
        geo.horizonY - 12 * sin(x / 173) - 7 * sin(x / 67 + 1.3)
    }

    private static func groundY(_ x: CGFloat, _ geo: RoadGeometry) -> CGFloat {
        geo.groundY + 5 * sin(x / 97 + 0.7)
    }

    /// Horizontaler Verlauf, der an Niveau-Grenzen weich in die nächste Landschaft übergeht.
    private static func blend(
        _ keyPath: KeyPath<SceneryTheme, Color>,
        input: Input,
        slots: Range<Double>,
        minX: CGFloat,
        width: CGFloat
    ) -> GraphicsContext.Shading {
        let span = slots.upperBound - slots.lowerBound
        var stops: [Gradient.Stop] = [
            .init(color: input.theme(atSlot: slots.lowerBound)[keyPath: keyPath], location: 0),
        ]
        // Die Grenze liegt einen halben Platz vor dem Tor.
        for gate in input.gates {
            let boundary = gate.slot - 0.5
            guard boundary > slots.lowerBound, boundary < slots.upperBound else { continue }
            let location = (boundary - slots.lowerBound) / span
            stops.append(.init(
                color: input.theme(atSlot: boundary - 0.01)[keyPath: keyPath],
                location: max(0, location - 0.09)
            ))
            stops.append(.init(
                color: input.theme(atSlot: boundary + 0.01)[keyPath: keyPath],
                location: min(1, location + 0.09)
            ))
        }
        stops.append(.init(color: input.theme(atSlot: slots.upperBound - 0.01)[keyPath: keyPath], location: 1))
        return .linearGradient(
            Gradient(stops: stops),
            startPoint: CGPoint(x: minX, y: 0),
            endPoint: CGPoint(x: minX + width, y: 0)
        )
    }

    // MARK: - Straße

    static let roadStart = -0.38
    static let roadWidth: CGFloat = 42

    private static func drawRoad(_ ctx: GraphicsContext, input: Input, slots: Range<Double>) {
        let geo = input.geometry
        let roadEnd = input.finishSlot + 0.3
        let from = max(roadStart, slots.lowerBound - 0.3)
        let to = min(roadEnd, slots.upperBound + 0.3)
        guard to > from else { return }

        var road = Path()
        road.move(to: geo.point(from))
        var slot = from
        while slot < to {
            slot = min(to, slot + 0.04)
            road.addLine(to: geo.point(slot))
        }
        let round = StrokeStyle(lineWidth: roadWidth + 7, lineCap: .round, lineJoin: .round)
        ctx.stroke(road, with: .color(ink), style: round)
        ctx.stroke(
            road,
            with: .color(input.night ? rgb(0.26, 0.28, 0.40) : rgb(0.40, 0.42, 0.53)),
            style: StrokeStyle(lineWidth: roadWidth, lineCap: .round, lineJoin: .round)
        )

        // Mittelstriche auf festem Raster — so passen sie an Abschnittsgrenzen zusammen.
        let step = 0.125
        var index = Int((from / step).rounded(.down))
        while Double(index) * step < to {
            let start = Double(index) * step
            index += 1
            guard start >= roadStart + 0.1, start + 0.06 <= roadEnd - 0.1 else { continue }
            var dash = Path()
            dash.move(to: geo.point(start))
            dash.addLine(to: geo.point(start + 0.06))
            let driven = start < input.paintedSlot
            ctx.stroke(
                dash,
                with: .color(driven ? rgb(1.0, 0.80, 0.22) : .white.opacity(0.85)),
                style: StrokeStyle(lineWidth: driven ? 4.5 : 3.5, lineCap: .round)
            )
        }
    }

    // MARK: - Objekte

    private static func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }

    private static func poly(_ points: [(CGFloat, CGFloat)]) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: CGPoint(x: first.0, y: first.1))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(x: point.0, y: point.1))
        }
        path.closeSubpath()
        return path
    }

    private static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }

    private static func stroke(_ c: GraphicsContext, _ points: [(CGFloat, CGFloat)], _ color: Color, _ width: CGFloat) {
        var path = Path()
        guard let first = points.first else { return }
        path.move(to: CGPoint(x: first.0, y: first.1))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(x: point.0, y: point.1))
        }
        FoxPainter.line(c, path, width: width, color: color)
    }

    private static func inked(_ c: GraphicsContext, _ path: Path, _ color: Color, _ line: CGFloat = 2) {
        FoxPainter.inked(c, path, fill: color, line: line)
    }

    /// Zeichnet ein Objekt; `base` ist der Fußpunkt (unten Mitte).
    static func draw(_ prop: SceneryProp, _ context: GraphicsContext, at base: CGPoint, scale: CGFloat, variant: Int) {
        var c = context
        c.translateBy(x: base.x, y: base.y)
        c.scaleBy(x: scale, y: scale)

        let leaf = rgb(0.30, 0.68, 0.36)
        let darkLeaf = rgb(0.18, 0.50, 0.34)
        let wood = rgb(0.60, 0.40, 0.26)
        let cream = rgb(0.99, 0.94, 0.84)
        let roofRed = rgb(0.86, 0.38, 0.28)
        let slate = rgb(0.42, 0.50, 0.66)
        let glass = rgb(0.56, 0.78, 0.95)

        switch prop {
        case .roundTree:
            inked(c, rect(-3, -18, 6, 18, r: 1.5), wood)
            inked(c, circle(0, -31, 16), leaf)
            c.fill(circle(-5, -36, 4.5), with: .color(.white.opacity(0.22)))

        case .pine:
            inked(c, rect(-2.5, -9, 5, 9, r: 1), wood)
            inked(c, poly([(-17, -7), (0, -30), (17, -7)]), darkLeaf)
            inked(c, poly([(-13, -22), (0, -43), (13, -22)]), darkLeaf)
            inked(c, poly([(-9, -36), (0, -55), (9, -36)]), darkLeaf)

        case .cypress:
            inked(c, rect(-2, -6, 4, 6), wood)
            inked(c, Path(ellipseIn: CGRect(x: -7.5, y: -62, width: 15, height: 58)), darkLeaf)

        case .palm:
            var trunk = Path()
            trunk.move(to: .zero)
            trunk.addQuadCurve(to: CGPoint(x: 7, y: -46), control: CGPoint(x: -3, y: -24))
            FoxPainter.line(c, trunk, width: 8, color: ink)
            FoxPainter.line(c, trunk, width: 4.5, color: wood)
            for tip in [(-24, -40), (-15, -64), (8, -70), (28, -60), (32, -38)] as [(CGFloat, CGFloat)] {
                var frond = Path()
                frond.move(to: CGPoint(x: 7, y: -46))
                frond.addQuadCurve(
                    to: CGPoint(x: tip.0, y: tip.1),
                    control: CGPoint(x: (7 + tip.0) / 2, y: min(CGFloat(-46), tip.1) - 12)
                )
                FoxPainter.line(c, frond, width: 8, color: ink)
                FoxPainter.line(c, frond, width: 4.5, color: leaf)
            }

        case .bush:
            var bush = Path()
            bush.addPath(circle(-10, -7, 9))
            bush.addPath(circle(10, -7, 9))
            bush.addPath(circle(0, -12, 11))
            c.stroke(bush, with: .color(ink), lineWidth: 4)
            c.fill(bush, with: .color(leaf))

        case .flowers:
            let colors = [rgb(1.0, 0.45, 0.55), rgb(1.0, 0.82, 0.25), rgb(1.0, 1.0, 1.0)]
            for (index, tip) in ([(-9, -11), (0, -16), (9, -10)] as [(CGFloat, CGFloat)]).enumerated() {
                stroke(c, [(tip.0 * 0.4, 0), (tip.0, tip.1)], darkLeaf, 2.2)
                inked(c, circle(tip.0, tip.1, 4), colors[(index + variant) % colors.count], 1.6)
            }

        case .lavender:
            c.fill(Path(ellipseIn: CGRect(x: -13, y: -7, width: 26, height: 10)), with: .color(darkLeaf))
            for tip in [(-11, -17), (-5.5, -22), (0, -24), (5.5, -22), (11, -17)] as [(CGFloat, CGFloat)] {
                stroke(c, [(tip.0 * 0.45, -4), (tip.0, tip.1)], rgb(0.55, 0.38, 0.88), 4.5)
            }

        case .sunflower:
            stroke(c, [(0, 0), (0, -30)], darkLeaf, 3)
            inked(c, Path(ellipseIn: CGRect(x: 1, y: -18, width: 10, height: 6)), leaf, 1.5)
            inked(c, circle(0, -35, 10), rgb(1.0, 0.80, 0.18))
            inked(c, circle(0, -35, 4.5), rgb(0.50, 0.30, 0.16), 1.5)

        case .lamp:
            stroke(c, [(0, 0), (0, -46)], ink, 3.5)
            inked(c, rect(-6, -60, 12, 14, r: 3), rgb(1.0, 0.88, 0.45))
            inked(c, rect(-8, -63, 16, 4, r: 2), slate, 1.6)

        case .vines:
            for x in [-15, 0, 15] as [CGFloat] {
                stroke(c, [(x, 0), (x, -14)], wood, 2.4)
                inked(c, circle(x, -15, 7.5), leaf, 1.8)
                c.fill(circle(x + 2, -12, 2.2), with: .color(rgb(0.52, 0.30, 0.70)))
                c.fill(circle(x - 2.5, -15, 2.2), with: .color(rgb(0.52, 0.30, 0.70)))
            }

        case .townhouse:
            let walls = [cream, rgb(0.98, 0.86, 0.78), rgb(0.90, 0.92, 0.96)]
            inked(c, rect(-23, -50, 46, 50), walls[variant % walls.count])
            inked(c, poly([(-26, -50), (-20, -66), (20, -66), (26, -50)]), slate)
            for row in 0..<2 {
                for column in 0..<3 {
                    c.fill(
                        rect(-17 + CGFloat(column) * 13, -44 + CGFloat(row) * 15, 8, 10, r: 1.5),
                        with: .color(glass)
                    )
                }
            }
            inked(c, rect(-4.5, -14, 9, 14, r: 2), wood, 1.6)

        case .cafe:
            inked(c, rect(-24, -42, 48, 42), rgb(0.99, 0.90, 0.74))
            inked(c, poly([(-27, -42), (0, -58), (27, -42)]), roofRed)
            let awning = poly([(-25, -27), (25, -27), (28, -18), (-28, -18)])
            inked(c, awning, .white)
            var stripes = c
            stripes.clip(to: awning)
            for index in stride(from: CGFloat(-28), to: 28, by: 14) {
                stripes.fill(rect(index, -28, 7, 12), with: .color(FoxPalette.scarf))
            }
            FoxPainter.line(c, awning, width: 2)
            c.fill(rect(-18, -15, 14, 11, r: 1.5), with: .color(glass))
            inked(c, rect(4, -16, 10, 16, r: 2), wood, 1.6)

        case .stoneHouse:
            inked(c, rect(-20, -26, 40, 26), rgb(0.97, 0.89, 0.72))
            inked(c, poly([(-24, -26), (0, -44), (24, -26)]), rgb(0.90, 0.50, 0.30))
            c.fill(rect(-13, -19, 9, 10, r: 1.5), with: .color(rgb(0.36, 0.60, 0.86)))
            inked(c, rect(3, -15, 9, 15, r: 2), rgb(0.36, 0.60, 0.86), 1.6)

        case .chalet:
            inked(c, rect(-20, -22, 40, 22), rgb(0.70, 0.46, 0.28))
            inked(c, poly([(-28, -20), (0, -44), (28, -20)]), rgb(0.44, 0.28, 0.20))
            stroke(c, [(-24, -22), (0, -42), (24, -22)], .white, 3)
            c.fill(rect(-12, -16, 9, 9, r: 1.5), with: .color(rgb(1.0, 0.88, 0.50)))
            inked(c, rect(3, -13, 8, 13, r: 2), rgb(0.44, 0.28, 0.20), 1.6)

        case .timberHouse:
            inked(c, rect(-20, -30, 40, 30), cream)
            stroke(c, [(-20, -15), (20, -15)], wood, 2.4)
            stroke(c, [(-20, -30), (0, -15), (20, -30)], wood, 2.4)
            stroke(c, [(0, -15), (0, 0)], wood, 2.4)
            inked(c, poly([(-25, -30), (0, -54), (25, -30)]), rgb(0.66, 0.30, 0.24))
            c.fill(rect(-14, -11, 8, 8, r: 1), with: .color(glass))
            c.fill(rect(6, -11, 8, 8, r: 1), with: .color(glass))

        case .sailboat:
            let sails = [FoxPalette.scarf, rgb(1.0, 0.80, 0.22), .white]
            inked(c, poly([(-16, -4), (16, -4), (10, 4), (-10, 4)]), .white)
            stroke(c, [(0, -4), (0, -38)], ink, 2)
            inked(c, poly([(2.5, -36), (2.5, -8), (19, -8)]), sails[variant % sails.count], 1.8)
            inked(c, poly([(-2.5, -31), (-2.5, -8), (-13, -8)]), .white, 1.8)

        case .parasol:
            stroke(c, [(0, 0), (0, -34)], ink, 2.6)
            var canopy = Path()
            canopy.move(to: CGPoint(x: -21, y: -30))
            canopy.addQuadCurve(to: CGPoint(x: 21, y: -30), control: CGPoint(x: 0, y: -60))
            canopy.closeSubpath()
            inked(c, canopy, variant % 2 == 0 ? FoxPalette.scarf : rgb(0.20, 0.60, 0.92))
            var wedge = c
            wedge.clip(to: canopy)
            wedge.fill(poly([(-7, -30), (0, -48), (7, -30)]), with: .color(.white))
            FoxPainter.line(c, canopy, width: 2)

        case .eiffel:
            var tower = Path()
            tower.move(to: CGPoint(x: -27, y: 0))
            tower.addQuadCurve(to: CGPoint(x: -5, y: -72), control: CGPoint(x: -9, y: -30))
            tower.addLine(to: CGPoint(x: -1.6, y: -116))
            tower.addLine(to: CGPoint(x: 1.6, y: -116))
            tower.addLine(to: CGPoint(x: 5, y: -72))
            tower.addQuadCurve(to: CGPoint(x: 27, y: 0), control: CGPoint(x: 9, y: -30))
            tower.addLine(to: CGPoint(x: 16, y: 0))
            tower.addQuadCurve(to: CGPoint(x: -16, y: 0), control: CGPoint(x: 0, y: -34))
            tower.closeSubpath()
            inked(c, tower, rgb(0.62, 0.52, 0.50), 2.2)
            inked(c, rect(-14, -40, 28, 5, r: 1.5), rgb(0.50, 0.42, 0.42), 1.8)
            inked(c, rect(-8, -74, 16, 4.5, r: 1.5), rgb(0.50, 0.42, 0.42), 1.8)
            stroke(c, [(0, -116), (0, -126)], ink, 2)

        case .mountain:
            inked(c, poly([(-74, 0), (0, -98), (74, 0)]), rgb(0.60, 0.67, 0.80), 2.4)
            inked(c, poly([(0, -98), (-24, -66), (-11, -72), (0, -60), (12, -73), (24, -66)]), .white, 2)

        case .lighthouse:
            let tower = poly([(-9, 0), (-6, -52), (6, -52), (9, 0)])
            inked(c, tower, .white)
            var bands = c
            bands.clip(to: tower)
            bands.fill(rect(-10, -40, 20, 10), with: .color(FoxPalette.scarf))
            bands.fill(rect(-10, -16, 20, 10), with: .color(FoxPalette.scarf))
            FoxPainter.line(c, tower, width: 2)
            inked(c, rect(-6, -63, 12, 11, r: 1.5), rgb(1.0, 0.88, 0.45), 1.8)
            inked(c, poly([(-8, -63), (0, -73), (8, -63)]), FoxPalette.scarf, 1.8)

        case .castle:
            inked(c, rect(-30, -40, 60, 40), cream)
            inked(c, poly([(-33, -40), (-24, -56), (24, -56), (33, -40)]), slate)
            for x in [-44, 28] as [CGFloat] {
                inked(c, rect(x, -54, 16, 54), cream)
                inked(c, poly([(x - 2.5, -54), (x + 8, -78), (x + 18.5, -54)]), slate)
                c.fill(rect(x + 5, -44, 6, 9, r: 3), with: .color(glass))
            }
            for x in [-20, -4, 12] as [CGFloat] {
                c.fill(rect(x, -32, 8, 10, r: 4), with: .color(glass))
            }
            inked(c, rect(-6, -15, 12, 15, r: 6), wood, 1.6)

        case .tvTower:
            inked(c, poly([(-5, 0), (-2.2, -78), (2.2, -78), (5, 0)]), rgb(0.86, 0.87, 0.90))
            inked(c, circle(0, -84, 11), rgb(0.80, 0.84, 0.90))
            c.fill(rect(-11, -86, 22, 3), with: .color(slate))
            stroke(c, [(0, -95), (0, -128)], FoxPalette.scarf, 3)
            stroke(c, [(0, -104), (0, -112)], .white, 3)

        case .columnGate:
            let sand = rgb(0.95, 0.86, 0.66)
            for index in 0..<6 {
                inked(c, rect(-33 + CGFloat(index) * 12.2, -36, 5.5, 36), sand, 1.6)
            }
            inked(c, rect(-37, -45, 74, 9, r: 1.5), sand)
            inked(c, rect(-22, -54, 44, 9, r: 1.5), sand)
            inked(c, poly([(-9, -54), (0, -66), (9, -54)]), rgb(0.42, 0.62, 0.56), 1.8)

        case .church:
            inked(c, rect(6, -24, 28, 24), .white)
            inked(c, poly([(3, -24), (20, -38), (37, -24)]), roofRed)
            inked(c, rect(-8, -50, 15, 50), .white)
            var dome = Path()
            dome.move(to: CGPoint(x: -9, y: -50))
            dome.addCurve(
                to: CGPoint(x: -0.5, y: -76),
                control1: CGPoint(x: -16, y: -62),
                control2: CGPoint(x: -2, y: -64)
            )
            dome.addCurve(
                to: CGPoint(x: 8, y: -50),
                control1: CGPoint(x: 1, y: -64),
                control2: CGPoint(x: 15, y: -62)
            )
            dome.closeSubpath()
            inked(c, dome, rgb(0.36, 0.62, 0.56))
            c.fill(rect(-3.5, -40, 6, 10, r: 3), with: .color(glass))
        }
    }
}
