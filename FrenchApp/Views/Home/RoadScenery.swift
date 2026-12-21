import SwiftUI

/// Kulissen-Objekte am Straßenrand — einfache Vektorformen mit Comic-Kontur.
enum SceneryProp: String, CaseIterable {
    case roundTree, pine, cypress, palm, bush, flowers, lavender, sunflower, lamp, vines
    case townhouse, cafe, stoneHouse, chalet, timberHouse, sailboat, parasol, mountain, church
    // Läden — selten statt eines Hauses, mit Schild in der Lernsprache.
    case bakery, supermarket, pharmacy, florist, postOffice
    // Wahrzeichen — jedes kommt auf der ganzen Strecke genau einmal vor.
    case eiffel, arcDeTriomphe, sacreCoeur, pontDuGard, windmill, summit, cableCar
    case lighthouse, ferrisWheel, castle, montSaintMichel
    case tvTower, columnGate, reichstag, cuckooHouse, watermill, fairytaleCastle, holstentor, cathedral

    var isLandmark: Bool {
        switch self {
        case .eiffel, .arcDeTriomphe, .sacreCoeur, .pontDuGard, .windmill, .summit, .cableCar,
             .lighthouse, .ferrisWheel, .castle, .montSaintMichel,
             .tvTower, .columnGate, .reichstag, .cuckooHouse, .watermill, .fairytaleCastle, .holstentor, .cathedral:
            return true
        default:
            return false
        }
    }

    var isShop: Bool {
        switch self {
        case .bakery, .supermarket, .pharmacy, .florist, .postOffice: return true
        default: return false
        }
    }

    /// Wohnhäuser, an deren Stelle ab und zu ein Laden steht.
    var isHouse: Bool {
        switch self {
        case .townhouse, .stoneHouse, .chalet, .timberHouse: return true
        default: return false
        }
    }

    /// Name auf dem Schild — in der Lernsprache.
    func label(_ direction: CourseDirection) -> String? {
        let german = direction == .german
        switch self {
        case .eiffel: return "Tour Eiffel"
        case .arcDeTriomphe: return "Arc de Triomphe"
        case .sacreCoeur: return "Sacré-Cœur"
        case .pontDuGard: return "Pont du Gard"
        case .windmill: return "Moulin de Daudet"
        case .summit: return german ? "Zugspitze" : "Mont Blanc"
        case .cableCar: return "Téléphérique"
        case .lighthouse: return german ? "Leuchtturm" : "Le Phare"
        case .ferrisWheel: return "Grande Roue"
        case .castle: return german ? "Marksburg" : "Chambord"
        case .montSaintMichel: return "Mont-Saint-Michel"
        case .tvTower: return "Fernsehturm"
        case .columnGate: return "Brandenburger Tor"
        case .reichstag: return "Reichstag"
        case .cuckooHouse: return "Kuckucksuhr"
        case .watermill: return "Wassermühle"
        case .fairytaleCastle: return "Neuschwanstein"
        case .holstentor: return "Holstentor"
        case .cathedral: return "Kölner Dom"
        case .bakery: return german ? "Bäckerei" : "Boulangerie"
        case .supermarket: return german ? "Supermarkt" : "Supermarché"
        case .pharmacy: return german ? "Apotheke" : "Pharmacie"
        case .florist: return german ? "Blumen" : "Fleuriste"
        case .postOffice: return german ? "Post" : "La Poste"
        default: return nil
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
    /// Wahrzeichen in der Reihenfolge, in der man an ihnen vorbeifährt.
    var landmarks: [SceneryProp] = []
    /// Läden, die gelegentlich ein Haus am Horizont ersetzen.
    var shops: [SceneryProp] = []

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
                farProps: [.townhouse, .cafe, .townhouse, .roundTree, .townhouse],
                midProps: [.roundTree, .lamp, .bush],
                nearProps: [.roundTree, .flowers, .bush, .flowers],
                landmarks: [.eiffel, .arcDeTriomphe, .sacreCoeur],
                shops: [.bakery, .pharmacy, .supermarket, .florist, .postOffice]
            )
        case .a2:
            return SceneryTheme(
                far: rgb(0.76, 0.70, 0.92), ground: rgb(0.80, 0.84, 0.46),
                farProps: [.stoneHouse, .cypress, .stoneHouse, .cypress, .church],
                midProps: [.lavender, .cypress, .lavender],
                nearProps: [.lavender, .sunflower, .lavender, .cypress],
                landmarks: [.pontDuGard, .windmill],
                shops: [.bakery, .pharmacy, .florist]
            )
        case .b1:
            return SceneryTheme(
                far: rgb(0.66, 0.78, 0.74), ground: rgb(0.48, 0.78, 0.52),
                farProps: [.mountain, .chalet, .mountain, .pine, .chalet],
                midProps: [.pine, .bush, .pine],
                nearProps: [.pine, .flowers, .pine, .bush],
                landmarks: [.summit, .cableCar],
                shops: [.bakery, .postOffice]
            )
        case .b2:
            return SceneryTheme(
                far: rgb(0.27, 0.66, 0.90), ground: rgb(0.97, 0.88, 0.62),
                farProps: [.sailboat, .sailboat, .sailboat],
                midProps: [.palm, .parasol, .bush],
                nearProps: [.palm, .parasol, .palm, .flowers],
                landmarks: [.lighthouse, .ferrisWheel]
            )
        case .c1:
            return SceneryTheme(
                far: rgb(0.68, 0.84, 0.70), ground: rgb(0.62, 0.82, 0.46),
                farProps: [.roundTree, .stoneHouse, .roundTree, .stoneHouse],
                midProps: [.vines, .roundTree, .vines],
                nearProps: [.vines, .flowers, .roundTree, .vines],
                landmarks: [.castle, .montSaintMichel],
                shops: [.bakery, .florist, .postOffice]
            )
        }
    }

    /// Deutschland: Berlin → Schwarzwald → Alpen → Küste → Rheintal.
    private static func german(_ level: CEFRLevel) -> SceneryTheme {
        switch level {
        case .a1:
            return SceneryTheme(
                far: rgb(0.76, 0.80, 0.88), ground: rgb(0.56, 0.80, 0.50),
                farProps: [.townhouse, .townhouse, .roundTree, .townhouse, .cafe],
                midProps: [.roundTree, .lamp, .bush],
                nearProps: [.roundTree, .flowers, .bush, .flowers],
                landmarks: [.tvTower, .columnGate, .reichstag],
                shops: [.bakery, .pharmacy, .supermarket, .florist, .postOffice]
            )
        case .a2:
            return SceneryTheme(
                far: rgb(0.42, 0.64, 0.52), ground: rgb(0.50, 0.78, 0.46),
                farProps: [.pine, .timberHouse, .pine, .timberHouse],
                midProps: [.pine, .bush, .pine],
                nearProps: [.pine, .flowers, .bush, .pine],
                landmarks: [.cuckooHouse, .watermill],
                shops: [.bakery, .postOffice, .florist]
            )
        case .b1:
            return SceneryTheme(
                far: rgb(0.66, 0.78, 0.76), ground: rgb(0.50, 0.80, 0.50),
                farProps: [.mountain, .church, .mountain, .chalet],
                midProps: [.pine, .bush, .roundTree],
                nearProps: [.flowers, .pine, .flowers, .bush],
                landmarks: [.summit, .fairytaleCastle],
                shops: [.bakery, .pharmacy]
            )
        case .b2:
            return SceneryTheme(
                far: rgb(0.34, 0.62, 0.84), ground: rgb(0.74, 0.84, 0.56),
                farProps: [.sailboat, .sailboat, .sailboat],
                midProps: [.bush, .timberHouse, .bush],
                nearProps: [.flowers, .bush, .roundTree, .flowers],
                landmarks: [.lighthouse, .holstentor]
            )
        case .c1:
            return SceneryTheme(
                far: rgb(0.66, 0.82, 0.70), ground: rgb(0.60, 0.80, 0.46),
                farProps: [.roundTree, .timberHouse, .roundTree, .timberHouse],
                midProps: [.vines, .roundTree, .vines],
                nearProps: [.vines, .flowers, .roundTree, .vines],
                landmarks: [.cathedral, .castle],
                shops: [.bakery, .florist]
            )
        }
    }
}

/// Wo Wahrzeichen, Häuser und Läden am Horizont stehen — rein deterministisch und
/// ohne Zeichnen, damit es testbar bleibt (jedes Wahrzeichen genau einmal, Läden
/// nie direkt nebeneinander).
enum SceneryLayout {
    struct Landmark: Equatable {
        let slot: Double
        let prop: SceneryProp
        let level: CEFRLevel
    }

    struct Spot: Equatable {
        let slot: Double
        let prop: SceneryProp
        let scale: CGFloat
        let variant: Int
    }

    /// Wahrzeichen gleichmäßig über die Strecke ihres Niveaus verteilt, höchstens
    /// eines pro fünf Halte (kurze Niveaus wie C1 bekommen nur eines).
    static func landmarks(gates: [RoadGate], finishSlot: Double, direction: CourseDirection) -> [Landmark] {
        var result: [Landmark] = []
        for (index, gate) in gates.enumerated() {
            let end = index + 1 < gates.count ? gates[index + 1].slot : finishSlot
            let span = end - gate.slot
            let list = SceneryTheme.theme(for: gate.level, direction: direction).landmarks
            guard !list.isEmpty, span > 0 else { continue }
            let count = min(list.count, max(1, Int(span / 5)))
            for j in 0..<count {
                let slot = gate.slot + span * Double(j + 1) / Double(count + 1)
                result.append(Landmark(slot: slot, prop: list[j], level: gate.level))
            }
        }
        return result
    }

    /// Abstand (in Halten), den gewöhnliche Horizont-Objekte zu einem Wahrzeichen halten.
    static let landmarkClearance = 0.65

    /// Horizont-Platz ohne Läden: zwei Plätze pro Halt, mit Zufall aus festem Seed.
    private static func baseSpot(
        k: Int, half: Int, finishSlot: Double, landmarkSlots: [Double],
        theme: (Double) -> SceneryTheme
    ) -> (spot: Spot, pick: Int)? {
        var random = SeededGenerator(seed: UInt64(bitPattern: Int64(k &* 62 &+ half &* 31 &+ 7)))
        let jitter = Double.random(in: -0.13...0.13, using: &random)
        let pick = Int.random(in: 0..<1000, using: &random)
        let scale = CGFloat.random(in: 0.85...1.1, using: &random)
        let slot = Double(k) + 0.25 + Double(half) * 0.5 + jitter
        guard slot > -0.4, slot < finishSlot + 1.2, pick % 6 != 0 else { return nil }
        guard !landmarkSlots.contains(where: { abs($0 - slot) < landmarkClearance }) else { return nil }
        let props = theme(slot).farProps
        guard !props.isEmpty else { return nil }
        return (Spot(slot: slot, prop: props[pick % props.count], scale: scale, variant: pick), pick)
    }

    /// Ein Horizont-Objekt. Läden ersetzen selten ein Haus — nur auf dem ersten Platz
    /// eines geraden Halts und nur, wenn der Platz danach belegt ist; so stehen nie
    /// zwei Läden direkt nebeneinander.
    static func farSpot(
        k: Int, half: Int, finishSlot: Double, landmarkSlots: [Double],
        theme: (Double) -> SceneryTheme
    ) -> Spot? {
        guard let (spot, pick) = baseSpot(
            k: k, half: half, finishSlot: finishSlot, landmarkSlots: landmarkSlots, theme: theme
        ) else { return nil }
        let shops = theme(spot.slot).shops
        let shopRoll = (pick / 6) % 3 == 0
        guard half == 0, k % 2 == 0, shopRoll, spot.prop.isHouse, !shops.isEmpty,
              baseSpot(k: k, half: 1, finishSlot: finishSlot, landmarkSlots: landmarkSlots, theme: theme) != nil
        else { return spot }
        return Spot(slot: spot.slot, prop: shops[(pick / 18) % shops.count], scale: 1, variant: pick)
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
        /// Dasselbe für Pralines Straße (rosa).
        var paintedPigSlot: Double = 0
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

        var landmarks: [SceneryLayout.Landmark] {
            SceneryLayout.landmarks(gates: gates, finishSlot: finishSlot, direction: direction)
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

        // 2. Objekte am Horizont: erst die Wahrzeichen (groß, weiter hinten), dann
        //    Häuser, Bäume und gelegentlich ein Laden.
        let firstSlot = Int(slots.lowerBound.rounded(.down)) - 1
        let lastSlot = Int(slots.upperBound.rounded(.up)) + 1
        let landmarks = input.landmarks
        let landmarkSlots = landmarks.map(\.slot)
        for landmark in landmarks where landmark.slot > slots.lowerBound - 1.2 && landmark.slot < slots.upperBound + 1.2 {
            let x = geo.x(landmark.slot)
            let sinks: CGFloat = landmark.prop == .montSaintMichel ? 8 : 4
            draw(landmark.prop, ctx, at: CGPoint(x: x, y: farY(x, geo) + sinks), scale: 1, variant: 0, direction: input.direction)
        }
        for k in firstSlot...lastSlot {
            for half in 0..<2 {
                guard let spot = SceneryLayout.farSpot(
                    k: k, half: half, finishSlot: input.finishSlot, landmarkSlots: landmarkSlots,
                    theme: input.theme(atSlot:)
                ) else { continue }
                let x = geo.x(spot.slot)
                let sinks: CGFloat = spot.prop == .sailboat ? 22 : 5
                draw(spot.prop, ctx, at: CGPoint(x: x, y: farY(x, geo) + sinks), scale: spot.scale,
                     variant: spot.variant, direction: input.direction)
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

        // Namensschilder der Wahrzeichen am Wiesenrand — in der Lernsprache.
        for landmark in landmarks where landmark.slot > slots.lowerBound - 1.2 && landmark.slot < slots.upperBound + 1.2 {
            guard let name = landmark.prop.label(input.direction) else { continue }
            let x = geo.x(landmark.slot)
            drawNameSign(ctx, name: name, at: CGPoint(x: x, y: groundY(x, geo) + 4))
        }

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
            let nearSign = landmarkSlots.contains { abs($0 - slot) < 0.45 }
            if bottom - top > 8, pickMid % 4 != 0, !nearSign {
                let prop = theme.midProps[pickMid % theme.midProps.count]
                let y = top + (bottom - top) * depthMid
                draw(prop, ctx, at: CGPoint(x: x, y: y), scale: 0.9 + depthMid * 0.2, variant: pickMid)
            }

            // Zwischen den Straßen (unter Filous Beschriftungen, über Pralines Straße).
            let pigY = geo.point(slot, lane: .grammar).y
            let nearTop = roadY + 78
            let nearBottom = pigY - 34
            if nearBottom - nearTop > 6 {
                let prop = theme.nearProps[pickNear % theme.nearProps.count]
                let y = nearTop + (nearBottom - nearTop) * depthNear
                draw(prop, ctx, at: CGPoint(x: x, y: y), scale: 0.95 + depthNear * 0.25, variant: pickNear)
                // Zweites, kleineres Objekt dazwischen, damit die Wiese nicht leer wirkt.
                if pickMid % 3 != 0 {
                    let x2 = geo.x(Double(k) + 0.02 + jitter)
                    let prop2 = theme.nearProps[(pickNear / 11) % theme.nearProps.count]
                    let y2 = nearTop + (nearBottom - nearTop) * (1 - depthNear) * 0.9 + 4
                    draw(prop2, ctx, at: CGPoint(x: x2, y: y2), scale: 0.8 + depthMid * 0.2, variant: pickMid)
                }
            }

            // Ganz vorn, unter Pralines Stationen: nur kleine Blumen und Büsche.
            let frontX = geo.x(Double(k) + jitter * 1.5)
            let frontTop = geo.point(Double(k), lane: .grammar).y + 66
            let frontBottom = size.height - 4
            if frontBottom - frontTop > 4 {
                let small = theme.nearProps.filter { $0 == .flowers || $0 == .bush || $0 == .lavender }
                let prop = small.isEmpty ? SceneryProp.flowers : small[(pickNear / 7) % small.count]
                let y = frontTop + (frontBottom - frontTop) * depthMid
                draw(prop, ctx, at: CGPoint(x: frontX, y: y), scale: 0.85, variant: pickMid)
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

        drawRoad(ctx, input: input, slots: slots, lane: .lessons)
        drawRoad(ctx, input: input, slots: slots, lane: .grammar)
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

    /// Holzschild auf zwei Pfosten mit dem Namen eines Wahrzeichens.
    private static func drawNameSign(_ ctx: GraphicsContext, name: String, at point: CGPoint) {
        let text = ctx.resolve(
            Text(name)
                .font(.system(size: 8.5, weight: .heavy, design: .rounded))
                .foregroundColor(rgb(1.0, 0.97, 0.88))
        )
        let size = text.measure(in: CGSize(width: 240, height: 40))
        let board = CGRect(x: point.x - size.width / 2 - 6, y: point.y, width: size.width + 12, height: size.height + 5)
        for postX in [board.minX + 6, board.maxX - 6] {
            stroke(ctx, [(postX, board.maxY), (postX, board.maxY + 7)], rgb(0.45, 0.30, 0.20), 2.6)
        }
        inked(ctx, Path(roundedRect: board, cornerRadius: 3.5), rgb(0.58, 0.38, 0.24), 1.8)
        ctx.draw(text, at: CGPoint(x: board.midX, y: board.midY), anchor: .center)
    }

    // MARK: - Straße

    static let roadStart = -0.38
    static let roadWidth: CGFloat = 42
    /// Pralines Weg ist schmaler: Sandweg mit Pflastersteinen.
    static let pigRoadWidth: CGFloat = 32

    private static func drawRoad(_ ctx: GraphicsContext, input: Input, slots: Range<Double>, lane: RoadLane) {
        let geo = input.geometry
        let roadEnd = input.finishSlot + 0.3
        let from = max(roadStart, slots.lowerBound - 0.3)
        let to = min(roadEnd, slots.upperBound + 0.3)
        guard to > from else { return }
        let pig = lane == .grammar
        let width = pig ? pigRoadWidth : roadWidth

        var road = Path()
        road.move(to: geo.point(from, lane: lane))
        var slot = from
        while slot < to {
            slot = min(to, slot + 0.04)
            road.addLine(to: geo.point(slot, lane: lane))
        }
        let round = StrokeStyle(lineWidth: width + 7, lineCap: .round, lineJoin: .round)
        ctx.stroke(road, with: .color(ink), style: round)
        let surface: Color
        if pig {
            surface = input.night ? rgb(0.52, 0.44, 0.40) : rgb(0.93, 0.81, 0.64)
        } else {
            surface = input.night ? rgb(0.26, 0.28, 0.40) : rgb(0.40, 0.42, 0.53)
        }
        ctx.stroke(road, with: .color(surface), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))

        if pig {
            // Pflastersteine an den Rändern, auf festem Raster wie die Mittelstriche.
            let stone = input.night ? rgb(0.44, 0.37, 0.34) : rgb(0.84, 0.70, 0.54)
            let step = 0.09
            var index = Int((from / step).rounded(.down))
            while Double(index) * step < to {
                let at = Double(index) * step
                index += 1
                guard at >= roadStart + 0.05, at <= roadEnd - 0.05 else { continue }
                let point = geo.point(at, lane: lane)
                let normal = geo.angle(at, lane: lane) + .pi / 2
                for side in [-1.0, 1.0] {
                    let offset = CGFloat(side) * 10.5
                    let center = CGPoint(
                        x: point.x + offset * CGFloat(cos(normal)),
                        y: point.y + offset * CGFloat(sin(normal))
                    )
                    ctx.fill(Path(ellipseIn: CGRect(x: center.x - 3.2, y: center.y - 2.2, width: 6.4, height: 4.4)), with: .color(stone))
                }
            }
        }
        let painted = pig ? input.paintedPigSlot : input.paintedSlot
        let drivenColor = pig ? rgb(0.95, 0.42, 0.66) : rgb(1.0, 0.80, 0.22)

        // Mittelstriche auf festem Raster — so passen sie an Abschnittsgrenzen zusammen.
        let step = 0.125
        var index = Int((from / step).rounded(.down))
        while Double(index) * step < to {
            let start = Double(index) * step
            index += 1
            guard start >= roadStart + 0.1, start + 0.06 <= roadEnd - 0.1 else { continue }
            var dash = Path()
            dash.move(to: geo.point(start, lane: lane))
            dash.addLine(to: geo.point(start + 0.06, lane: lane))
            let driven = start < painted
            ctx.stroke(
                dash,
                with: .color(driven ? drivenColor : .white.opacity(pig ? 0.95 : 0.85)),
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
    static func draw(
        _ prop: SceneryProp, _ context: GraphicsContext, at base: CGPoint, scale: CGFloat, variant: Int,
        direction: CourseDirection = .french
    ) {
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
        let sand = rgb(0.95, 0.86, 0.66)
        let dark = rgb(0.30, 0.24, 0.26)

        /// Ladenschild mit dem Namen in der Lernsprache.
        func sign(_ y: CGFloat, fill: Color, text textColor: Color = .white, minWidth: CGFloat = 0) {
            guard let label = prop.label(direction) else { return }
            let text = c.resolve(
                Text(label)
                    .font(.system(size: 6.5, weight: .heavy, design: .rounded))
                    .foregroundColor(textColor)
            )
            let size = text.measure(in: CGSize(width: 200, height: 20))
            let width = max(minWidth, size.width + 8)
            inked(c, rect(-width / 2, y, width, 10, r: 2.5), fill, 1.4)
            c.draw(text, at: CGPoint(x: 0, y: y + 5), anchor: .center)
        }

        /// Rundbogen-Öffnung mit Fußpunkt `bottom`.
        func archway(_ cx: CGFloat, bottom: CGFloat, width w: CGFloat, height h: CGFloat) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: cx - w / 2, y: bottom))
            path.addLine(to: CGPoint(x: cx - w / 2, y: bottom - h + w / 2))
            path.addCurve(
                to: CGPoint(x: cx + w / 2, y: bottom - h + w / 2),
                control1: CGPoint(x: cx - w / 2, y: bottom - h - w * 0.15),
                control2: CGPoint(x: cx + w / 2, y: bottom - h - w * 0.15)
            )
            path.addLine(to: CGPoint(x: cx + w / 2, y: bottom))
            path.closeSubpath()
            return path
        }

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
            // Varianten: Fassade, Etagen, Dachform, Fensterläden.
            let walls = [cream, rgb(0.98, 0.86, 0.78), rgb(0.90, 0.92, 0.96), rgb(0.99, 0.93, 0.70), rgb(0.84, 0.92, 0.85)]
            let floors = 2 + (variant / 5) % 2
            let height = CGFloat(floors) * 15 + 20
            let shutters: [Color?] = [nil, rgb(0.30, 0.52, 0.80), rgb(0.36, 0.62, 0.44)]
            let shutter = shutters[(variant / 30) % shutters.count]
            inked(c, rect(-23, -height, 46, height), walls[variant % walls.count])
            switch (variant / 10) % 3 {
            case 0:
                inked(c, poly([(-26, -height), (-20, -height - 16), (20, -height - 16), (26, -height)]), slate)
                c.fill(rect(-4, -height - 12, 8, 8, r: 1.5), with: .color(glass))
            case 1:
                inked(c, poly([(-27, -height), (0, -height - 20), (27, -height)]), roofRed)
            default:
                inked(c, rect(-25, -height - 5, 50, 5, r: 1.5), rgb(0.80, 0.76, 0.72), 1.6)
            }
            for row in 0..<floors {
                for column in 0..<3 {
                    let wx = -17 + CGFloat(column) * 13
                    let wy = -height + 6 + CGFloat(row) * 15
                    c.fill(rect(wx, wy, 8, 10, r: 1.5), with: .color(glass))
                    if let shutter {
                        c.fill(rect(wx - 2.4, wy, 2, 10), with: .color(shutter))
                        c.fill(rect(wx + 8.4, wy, 2, 10), with: .color(shutter))
                    }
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
            // Provence-Häuschen: Wandfarbe, Breite und Farbe der Läden variieren.
            let walls = [rgb(0.97, 0.89, 0.72), rgb(0.96, 0.82, 0.68), rgb(0.93, 0.90, 0.82)]
            let shutters = [rgb(0.36, 0.60, 0.86), rgb(0.40, 0.66, 0.52), rgb(0.62, 0.52, 0.82)]
            let shutter = shutters[(variant / 3) % shutters.count]
            let wide = (variant / 9) % 2 == 1
            let w: CGFloat = wide ? 48 : 40
            inked(c, rect(-w / 2, -26, w, 26), walls[variant % walls.count])
            inked(c, poly([(-w / 2 - 4, -26), (0, -44), (w / 2 + 4, -26)]), rgb(0.90, 0.50, 0.30))
            c.fill(rect(-w / 2 + 7, -19, 9, 10, r: 1.5), with: .color(shutter))
            if wide {
                c.fill(rect(w / 2 - 25, -19, 9, 10, r: 1.5), with: .color(shutter))
            }
            inked(c, rect(w / 2 - 13, -15, 9, 15, r: 2), shutter, 1.6)

        case .chalet:
            inked(c, rect(-20, -22, 40, 22), rgb(0.70, 0.46, 0.28))
            inked(c, poly([(-28, -20), (0, -44), (28, -20)]), rgb(0.44, 0.28, 0.20))
            stroke(c, [(-24, -22), (0, -42), (24, -22)], .white, 3)
            c.fill(rect(-12, -16, 9, 9, r: 1.5), with: .color(rgb(1.0, 0.88, 0.50)))
            inked(c, rect(3, -13, 8, 13, r: 2), rgb(0.44, 0.28, 0.20), 1.6)
            if variant % 2 == 0 {
                // Blumenkasten mit Geranien
                c.fill(rect(-14, -7.5, 13, 3, r: 1), with: .color(wood))
                for x in [-12, -8, -4] as [CGFloat] {
                    c.fill(circle(x, -8.5, 2), with: .color(FoxPalette.scarf))
                }
            }

        case .timberHouse:
            // Fachwerk: Dachfarbe, Gefache und Blumenkästen variieren.
            let roofs = [rgb(0.66, 0.30, 0.24), rgb(0.40, 0.32, 0.30), rgb(0.56, 0.36, 0.22)]
            let walls = [cream, rgb(0.98, 0.92, 0.80), rgb(1.0, 0.98, 0.95)]
            inked(c, rect(-20, -30, 40, 30), walls[(variant / 3) % walls.count])
            stroke(c, [(-20, -15), (20, -15)], wood, 2.4)
            if (variant / 9) % 2 == 0 {
                stroke(c, [(-20, -30), (0, -15), (20, -30)], wood, 2.4)
            } else {
                stroke(c, [(-20, -30), (-7, -15)], wood, 2.4)
                stroke(c, [(20, -30), (7, -15)], wood, 2.4)
            }
            stroke(c, [(0, -15), (0, 0)], wood, 2.4)
            inked(c, poly([(-25, -30), (0, -54), (25, -30)]), roofs[variant % roofs.count])
            c.fill(rect(-14, -11, 8, 8, r: 1), with: .color(glass))
            c.fill(rect(6, -11, 8, 8, r: 1), with: .color(glass))
            if (variant / 18) % 2 == 0 {
                for x in [-15, 5] as [CGFloat] {
                    c.fill(rect(x, -3.5, 10, 2.5, r: 1), with: .color(wood))
                    c.fill(circle(x + 3, -4.5, 1.8), with: .color(rgb(1.0, 0.45, 0.55)))
                    c.fill(circle(x + 7, -4.5, 1.8), with: .color(rgb(1.0, 0.82, 0.25)))
                }
            }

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

        // MARK: Läden

        case .bakery:
            inked(c, rect(-23, -46, 46, 46), cream)
            inked(c, poly([(-26, -46), (-20, -58), (20, -58), (26, -46)]), slate)
            c.fill(rect(-15, -41, 8, 9, r: 1.5), with: .color(glass))
            c.fill(rect(7, -41, 8, 9, r: 1.5), with: .color(glass))
            sign(-29, fill: rgb(0.55, 0.32, 0.20))
            let awning = poly([(-23, -18), (23, -18), (26, -12), (-26, -12)])
            inked(c, awning, cream)
            var stripes = c
            stripes.clip(to: awning)
            for x in stride(from: CGFloat(-26), to: 26, by: 10) {
                stripes.fill(rect(x, -19, 5, 8), with: .color(rgb(0.62, 0.38, 0.22)))
            }
            FoxPainter.line(c, awning, width: 1.8)
            c.fill(rect(-19, -10, 20, 10, r: 1), with: .color(glass))
            if direction == .german {
                // Brezel im Schaufenster
                var pretzel = Path()
                pretzel.addEllipse(in: CGRect(x: -15, y: -8, width: 6, height: 6))
                pretzel.addEllipse(in: CGRect(x: -11, y: -8, width: 6, height: 6))
                c.stroke(pretzel, with: .color(rgb(0.70, 0.42, 0.18)), lineWidth: 1.8)
            } else {
                stroke(c, [(-16, -3), (-5, -7)], rgb(0.86, 0.62, 0.30), 2.6)
                stroke(c, [(-15, -6), (-6, -3)], rgb(0.86, 0.62, 0.30), 2.6)
            }
            inked(c, rect(6, -11, 9, 11, r: 2), wood, 1.6)

        case .supermarket:
            inked(c, rect(-32, -30, 64, 30), rgb(0.95, 0.96, 0.98))
            sign(-36, fill: rgb(0.22, 0.46, 0.86), minWidth: 58)
            c.fill(rect(-28, -21, 38, 17, r: 1), with: .color(glass))
            stroke(c, [(-15, -21), (-15, -4)], .white, 1.4)
            stroke(c, [(-2, -21), (-2, -4)], .white, 1.4)
            inked(c, rect(15, -19, 12, 19, r: 1.5), glass, 1.6)
            stroke(c, [(21, -19), (21, 0)], .white, 1.2)

        case .pharmacy:
            inked(c, rect(-23, -44, 46, 44), .white)
            inked(c, rect(-25, -49, 50, 5, r: 1.5), rgb(0.80, 0.78, 0.76), 1.6)
            for x in [-17, -4, 9] as [CGFloat] {
                c.fill(rect(x, -40, 8, 9, r: 1.5), with: .color(glass))
            }
            sign(-27, fill: rgb(0.20, 0.62, 0.40))
            if direction == .german {
                inked(c, circle(29, -32, 6.5), FoxPalette.scarf, 1.6)
                let a = c.resolve(Text("A").font(.system(size: 8, weight: .black, design: .serif)).foregroundColor(.white))
                c.draw(a, at: CGPoint(x: 29, y: -32), anchor: .center)
            } else {
                let green = rgb(0.24, 0.78, 0.40)
                inked(c, rect(26.5, -39, 5, 14, r: 1), green, 1.2)
                inked(c, rect(22, -34.5, 14, 5, r: 1), green, 1.2)
                c.fill(rect(27.3, -38.2, 3.4, 12.4), with: .color(green))
            }
            c.fill(rect(-19, -13, 16, 11, r: 1), with: .color(glass))
            inked(c, rect(5, -14, 10, 14, r: 2), rgb(0.20, 0.62, 0.40), 1.6)

        case .florist:
            inked(c, rect(-22, -42, 44, 42), rgb(0.99, 0.90, 0.92))
            inked(c, poly([(-25, -42), (0, -56), (25, -42)]), roofRed)
            c.fill(rect(-6, -37, 12, 8, r: 1.5), with: .color(glass))
            c.fill(rect(-8, -29.5, 16, 2.5, r: 1), with: .color(wood))
            sign(-26, fill: rgb(0.80, 0.30, 0.52))
            let awning = poly([(-22, -15), (22, -15), (25, -10), (-25, -10)])
            inked(c, awning, .white)
            var stripes = c
            stripes.clip(to: awning)
            for x in stride(from: CGFloat(-25), to: 25, by: 10) {
                stripes.fill(rect(x, -16, 5, 7), with: .color(rgb(1.0, 0.56, 0.70)))
            }
            FoxPainter.line(c, awning, width: 1.8)
            let blooms = [rgb(1.0, 0.45, 0.55), rgb(1.0, 0.82, 0.25), rgb(0.62, 0.52, 0.92), .white]
            for (index, x) in ([-18, -12, -6, 6, 12, 18] as [CGFloat]).enumerated() {
                inked(c, rect(x - 2.5, -5, 5, 5, r: 1), slate, 1)
                c.fill(circle(x, -7, 2.6), with: .color(blooms[(index + variant) % blooms.count]))
            }

        case .postOffice:
            inked(c, rect(-24, -44, 48, 44), rgb(0.96, 0.93, 0.86))
            inked(c, poly([(-27, -44), (0, -58), (27, -44)]), slate)
            c.fill(rect(-16, -38, 8, 9, r: 1.5), with: .color(glass))
            c.fill(rect(8, -38, 8, 9, r: 1.5), with: .color(glass))
            sign(-26, fill: rgb(1.0, 0.80, 0.12), text: ink)
            c.fill(rect(-18, -13, 8, 8, r: 1), with: .color(glass))
            inked(c, rect(-5, -14, 10, 14, r: 2), wood, 1.6)
            inked(c, rect(13, -13, 8, 10, r: 2), rgb(1.0, 0.80, 0.12), 1.4)
            stroke(c, [(14.5, -9), (19.5, -9)], ink, 1.2)

        // MARK: Wahrzeichen

        case .arcDeTriomphe:
            inked(c, rect(-30, -58, 60, 58), sand)
            inked(c, archway(0, bottom: 0, width: 22, height: 38), rgb(0.62, 0.70, 0.84), 1.8)
            inked(c, rect(-33, -66, 66, 8, r: 1.5), sand)
            stroke(c, [(-30, -47), (30, -47)], rgb(0.78, 0.66, 0.46), 1.6)
            c.fill(rect(-25, -42, 8, 14, r: 1), with: .color(rgb(0.86, 0.76, 0.56)))
            c.fill(rect(17, -42, 8, 14, r: 1), with: .color(rgb(0.86, 0.76, 0.56)))
            stroke(c, [(0, -66), (0, -82)], ink, 1.6)
            c.fill(rect(0, -82, 4, 6), with: .color(rgb(0.16, 0.30, 0.70)))
            c.fill(rect(4, -82, 4, 6), with: .color(.white))
            c.fill(rect(8, -82, 4, 6), with: .color(FoxPalette.scarf))
            c.stroke(rect(0, -82, 12, 6), with: .color(ink), lineWidth: 1)

        case .sacreCoeur:
            let white = rgb(0.98, 0.97, 0.93)
            inked(c, rect(-30, -28, 60, 28), white)
            for x in [-20, 20] as [CGFloat] {
                inked(c, rect(x - 5, -40, 10, 12), white, 1.6)
                var small = Path()
                small.move(to: CGPoint(x: x - 6, y: -40))
                small.addCurve(to: CGPoint(x: x + 6, y: -40), control1: CGPoint(x: x - 6, y: -53), control2: CGPoint(x: x + 6, y: -53))
                small.closeSubpath()
                inked(c, small, white, 1.6)
            }
            inked(c, rect(-10, -52, 20, 24), white)
            var dome = Path()
            dome.move(to: CGPoint(x: -12, y: -52))
            dome.addCurve(to: CGPoint(x: 0, y: -84), control1: CGPoint(x: -13, y: -70), control2: CGPoint(x: -6, y: -80))
            dome.addCurve(to: CGPoint(x: 12, y: -52), control1: CGPoint(x: 6, y: -80), control2: CGPoint(x: 13, y: -70))
            dome.closeSubpath()
            inked(c, dome, white)
            inked(c, rect(-2.5, -92, 5, 8, r: 1), white, 1.4)
            stroke(c, [(0, -92), (0, -99)], ink, 1.4)
            stroke(c, [(-2.5, -96), (2.5, -96)], ink, 1.4)
            for x in [-14, 0, 14] as [CGFloat] {
                c.fill(archway(x, bottom: 0, width: 7, height: 13), with: .color(rgb(0.56, 0.62, 0.78)))
            }

        case .pontDuGard:
            let stone = rgb(0.93, 0.80, 0.56)
            let hole = rgb(0.66, 0.78, 0.92)
            inked(c, rect(-62, -66, 124, 66), stone)
            for cx in [-41, 0, 41] as [CGFloat] {
                c.fill(archway(cx, bottom: 0, width: 28, height: 30), with: .color(hole))
            }
            for cx in [-50, -25, 0, 25, 50] as [CGFloat] {
                c.fill(archway(cx, bottom: -36, width: 17, height: 18), with: .color(hole))
            }
            for index in 0..<11 {
                c.fill(archway(-55 + CGFloat(index) * 11, bottom: -57.5, width: 6.5, height: 7), with: .color(hole))
            }
            stroke(c, [(-62, -35), (62, -35)], ink, 1.6)
            stroke(c, [(-62, -57), (62, -57)], ink, 1.6)
            c.fill(rect(-66, -4, 132, 6, r: 3), with: .color(rgb(0.40, 0.66, 0.90)))

        case .windmill:
            inked(c, poly([(-12, 0), (-8, -42), (8, -42), (12, 0)]), cream)
            inked(c, archway(0, bottom: 0, width: 7, height: 11), wood, 1.4)
            c.fill(circle(0, -27, 2.6), with: .color(glass))
            inked(c, poly([(-10, -42), (0, -55), (10, -42)]), roofRed)
            for angle in [20.0, 110, 200, 290] {
                var blade = c
                blade.translateBy(x: 0, y: -45)
                blade.rotate(by: .degrees(angle))
                inked(blade, rect(3, -3.5, 28, 7, r: 1), .white, 1.6)
                stroke(blade, [(5, 0), (30, 0)], wood, 1)
            }
            inked(c, circle(0, -45, 3), wood, 1.4)

        case .summit:
            inked(c, poly([(-92, 0), (-30, -96), (-14, -84), (14, -128), (92, 0)]), rgb(0.56, 0.62, 0.76), 2.4)
            inked(c, poly([(14, -128), (-2, -102), (6, -106), (14, -96), (22, -108), (30, -100)]), .white, 2)
            inked(c, poly([(-30, -96), (-40, -81), (-30, -86), (-23, -80)]), .white, 1.8)
            if direction == .german {
                stroke(c, [(14, -128), (14, -143)], ink, 2)
                stroke(c, [(9, -138), (19, -138)], ink, 2)
            }

        case .cableCar:
            inked(c, rect(-60, -14, 22, 14, r: 2), cream)
            inked(c, poly([(-62, -14), (-49, -23), (-36, -14)]), roofRed)
            stroke(c, [(10, 0), (16, -80)], ink, 3)
            stroke(c, [(22, 0), (16, -80)], ink, 3)
            stroke(c, [(12, -28), (20, -28)], ink, 2)
            stroke(c, [(10, -80), (22, -80)], ink, 2.6)
            stroke(c, [(-48, -21), (16, -80), (62, -112)], ink, 1.4)
            stroke(c, [(40, -97), (40, -88)], ink, 1.6)
            inked(c, rect(32, -88, 16, 13, r: 3), FoxPalette.scarf, 1.8)
            c.fill(rect(35, -85, 10, 5, r: 1), with: .color(glass))

        case .ferrisWheel:
            stroke(c, [(-24, 0), (0, -52), (24, 0)], ink, 3)
            inked(c, rect(-28, -4, 56, 4, r: 1.5), slate, 1.4)
            c.stroke(circle(0, -52, 40), with: .color(ink), lineWidth: 3)
            c.stroke(circle(0, -52, 34), with: .color(ink.opacity(0.6)), lineWidth: 1.2)
            let cabins = [FoxPalette.scarf, rgb(1.0, 0.80, 0.22), rgb(0.20, 0.60, 0.92)]
            for index in 0..<8 {
                let angle = Double(index) * .pi / 4
                let tip = (CGFloat(cos(angle)) * 40, -52 + CGFloat(sin(angle)) * 40)
                stroke(c, [(0, -52), tip], ink, 1.2)
                let cabinAngle = angle + .pi / 8
                let px = CGFloat(cos(cabinAngle)) * 40
                let py = -52 + CGFloat(sin(cabinAngle)) * 40
                inked(c, rect(px - 4, py, 8, 7, r: 2), cabins[index % cabins.count], 1.2)
            }
            inked(c, circle(0, -52, 4), .white, 1.4)

        case .montSaintMichel:
            let stone = rgb(0.74, 0.70, 0.66)
            let pale = rgb(0.86, 0.82, 0.76)
            c.fill(Path(ellipseIn: CGRect(x: -72, y: -6, width: 144, height: 10)), with: .color(rgb(0.70, 0.84, 0.94)))
            inked(c, poly([(-56, 0), (-34, -22), (-18, -40), (18, -40), (34, -22), (56, 0)]), stone)
            for (x, y) in [(-36, -12), (-24, -24), (24, -24), (36, -12), (-8, -32), (10, -32)] as [(CGFloat, CGFloat)] {
                inked(c, rect(x - 5, y - 8, 10, 8), cream, 1.3)
                inked(c, poly([(x - 6, y - 8), (x, y - 13), (x + 6, y - 8)]), slate, 1.3)
            }
            inked(c, rect(-16, -62, 32, 22), pale)
            inked(c, poly([(-19, -62), (0, -74), (19, -62)]), slate)
            inked(c, rect(-4, -86, 8, 16), pale, 1.6)
            inked(c, poly([(-5, -86), (0, -114), (5, -86)]), slate, 1.6)
            c.fill(circle(0, -116, 2.2), with: .color(rgb(1.0, 0.80, 0.22)))
            for x in [-10, -2, 6] as [CGFloat] {
                c.fill(archway(x + 2, bottom: -46, width: 5, height: 8), with: .color(glass))
            }

        case .reichstag:
            inked(c, rect(-44, -34, 88, 34), sand)
            for x in [-48, 34] as [CGFloat] {
                inked(c, rect(x, -42, 14, 42), sand)
            }
            var dome = Path()
            dome.move(to: CGPoint(x: -18, y: -34))
            dome.addCurve(to: CGPoint(x: 18, y: -34), control1: CGPoint(x: -18, y: -62), control2: CGPoint(x: 18, y: -62))
            dome.closeSubpath()
            inked(c, dome, glass)
            for x in [-9, 0, 9] as [CGFloat] {
                stroke(c, [(x, -34), (x * 0.45, -54)], .white, 1.2)
            }
            for index in 0..<6 {
                inked(c, rect(-17 + CGFloat(index) * 6.2, -28, 3.4, 20), .white, 1.1)
            }
            inked(c, poly([(-21, -28), (0, -36), (21, -28)]), sand, 1.6)
            stroke(c, [(-22, -7), (22, -7)], ink, 1.6)
            stroke(c, [(-41, -42), (-41, -54)], ink, 1.4)
            c.fill(rect(-41, -54, 7, 2.4), with: .color(ink))
            c.fill(rect(-41, -51.6, 7, 2.4), with: .color(FoxPalette.scarf))
            c.fill(rect(-41, -49.2, 7, 2.4), with: .color(rgb(1.0, 0.80, 0.22)))

        case .cuckooHouse:
            inked(c, rect(-20, -40, 40, 40), wood)
            inked(c, poly([(-28, -38), (0, -64), (28, -38)]), rgb(0.44, 0.28, 0.20))
            stroke(c, [(-23, -41), (0, -61), (23, -41)], leaf, 2.6)
            inked(c, rect(-4, -52, 8, 8, r: 1), cream, 1.4)
            stroke(c, [(0, -48), (7, -48)], ink, 1.2)
            inked(c, Path(ellipseIn: CGRect(x: 5, y: -52, width: 9, height: 6)), rgb(0.95, 0.75, 0.30), 1.2)
            inked(c, circle(0, -22, 10.5), .white, 1.8)
            stroke(c, [(0, -22), (0, -29)], ink, 1.6)
            stroke(c, [(0, -22), (5, -20)], ink, 1.6)
            for x in [-14, 14] as [CGFloat] {
                inked(c, rect(x - 2.5, -14, 5, 9, r: 2.5), rgb(0.50, 0.32, 0.18), 1.2)
            }

        case .watermill:
            inked(c, rect(-30, -30, 36, 30), rgb(0.82, 0.78, 0.72))
            inked(c, poly([(-34, -30), (-12, -48), (10, -30)]), roofRed)
            c.fill(rect(-23, -23, 8, 8, r: 1), with: .color(glass))
            inked(c, rect(-9, -14, 8, 14, r: 2), wood, 1.4)
            c.fill(rect(0, -3, 46, 5, r: 2), with: .color(rgb(0.40, 0.66, 0.90)))
            inked(c, circle(22, -17, 17), wood, 2)
            c.stroke(circle(22, -17, 11), with: .color(ink), lineWidth: 1.4)
            for index in 0..<6 {
                let angle = Double(index) * .pi / 3
                stroke(c, [(22, -17), (22 + CGFloat(cos(angle)) * 17, -17 + CGFloat(sin(angle)) * 17)], ink, 1.4)
            }
            inked(c, circle(22, -17, 3), rgb(0.44, 0.28, 0.20), 1.2)

        case .fairytaleCastle:
            let white = rgb(0.97, 0.96, 0.94)
            let roof = rgb(0.36, 0.46, 0.66)
            inked(c, poly([(-42, 0), (-30, -12), (32, -12), (44, 0)]), rgb(0.60, 0.58, 0.56))
            inked(c, rect(-16, -58, 30, 46), white)
            inked(c, poly([(-19, -58), (-1, -72), (17, -58)]), roof)
            inked(c, rect(-31, -86, 11, 74), white)
            inked(c, poly([(-33, -86), (-25.5, -110), (-18, -86)]), roof)
            inked(c, rect(16, -72, 12, 60), white)
            inked(c, poly([(14, -72), (22, -94), (30, -72)]), roof)
            inked(c, rect(-6, -82, 7, 24), white, 1.6)
            inked(c, poly([(-7.5, -82), (-2.5, -96), (2.5, -82)]), roof, 1.6)
            for (x, y) in [(-27.5, -74), (-27.5, -56), (20, -60), (-9, -48), (3, -48), (-9, -32), (3, -32)] as [(CGFloat, CGFloat)] {
                c.fill(archway(x + 2, bottom: y + 8, width: 4, height: 8), with: .color(glass))
            }

        case .holstentor:
            let brick = rgb(0.72, 0.36, 0.28)
            let roof = rgb(0.38, 0.60, 0.52)
            for x in [-36, 14] as [CGFloat] {
                inked(c, rect(x, -48, 22, 48, r: 3), brick)
                inked(c, poly([(x - 3, -48), (x + 11, -76), (x + 25, -48)]), roof)
                for y in [-40, -28] as [CGFloat] {
                    c.fill(archway(x + 11, bottom: y + 7, width: 5, height: 7), with: .color(cream))
                }
            }
            inked(c, rect(-15, -44, 30, 44), brick)
            inked(c, poly([(-17, -44), (0, -62), (17, -44)]), roof)
            c.fill(archway(0, bottom: 0, width: 14, height: 20), with: .color(dark))
            c.fill(rect(-11, -36, 22, 4), with: .color(cream.opacity(0.85)))

        case .cathedral:
            let stone = rgb(0.52, 0.50, 0.54)
            inked(c, rect(-12, -50, 24, 50), stone)
            for x in [-30, 12] as [CGFloat] {
                inked(c, rect(x, -80, 18, 80), stone)
                inked(c, poly([(x - 1, -80), (x + 9, -134), (x + 19, -80)]), stone)
                stroke(c, [(x + 9, -134), (x + 9, -140)], ink, 1.6)
                for y in [-66, -44] as [CGFloat] {
                    c.fill(poly([(x + 6, y + 10), (x + 6, y + 3), (x + 9, y - 2), (x + 12, y + 3), (x + 12, y + 10)]), with: .color(glass))
                }
            }
            inked(c, circle(0, -36, 5.5), glass, 1.4)
            c.fill(poly([(-6, 0), (-6, -14), (0, -24), (6, -14), (6, 0)]), with: .color(dark))
        }
    }
}
