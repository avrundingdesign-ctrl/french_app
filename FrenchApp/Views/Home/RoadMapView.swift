import SwiftUI

/// Die Straße: horizontal wischbare Karte mit zwei Fahrbahnen — oben fährt Filou
/// von Lektion zu Lektion, unten Praline von Grammatik-Station zu Station. Am Ende
/// jedes Niveaus wartet eine Ziellinie, über die beide nur gemeinsam kommen.
///
/// Gezeichnet wird in Abschnitten, damit von den gut 15.000 Punkten Breite immer
/// nur der sichtbare Teil existiert. Die Halte liegen als eigene, durchsichtige
/// Ebene über der Landschaft (sonst überdeckt der nächste Abschnitt Halte am Rand),
/// die Autos noch einmal darüber.
struct RoadMapView: View {
    let map: RoadMap
    let direction: CourseDirection
    /// Solange eine Lektion/Prüfung im Vordergrund liegt, wartet die Fahrt.
    let isCovered: Bool
    /// Hochzählen springt zu Filous Auto.
    let jumpToCar: Int
    /// Hochzählen springt zu Pralines Auto.
    var jumpToPig: Int = 0
    let selectedStopID: String?
    let onTap: (RoadStop) -> Void

    /// Fahrzustand eines Autos.
    struct Vehicle: Equatable {
        /// Wo das Auto gerade gezeichnet wird (läuft beim Fahren der Zielposition nach).
        var shown: Double?
        /// Bis hierhin ist die Mittellinie eingefärbt.
        var painted = 0.0
        var driving = false
        var mood: FoxMood = .idle
        /// Halt, der erst bei Ankunft des Autos aufspringt.
        var pendingStopID: String?
    }

    @State private var fox = Vehicle()
    @State private var pig = Vehicle()
    @State private var arrivalBurst = 0
    @State private var scrollDriver = RoadScrollDriver()
    /// Nur diese Abschnitte werden gezeichnet; der Rest ist leerer Platzhalter.
    @State private var visibleChunks: ClosedRange<Int> = 0...2
    /// Liegt ein Auto außerhalb des Bildschirms: auf welcher Seite.
    @State private var foxOffscreen: HorizontalEdge?
    @State private var pigOffscreen: HorizontalEdge?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Das Auto steht bei 40 % der Bildschirmbreite — rechts davon liegt, was kommt.
    private static let carAnchor: CGFloat = 0.4

    private func storageKey(_ lane: RoadLane) -> String {
        lane == .lessons ? "road.carSlot.\(direction.rawValue)" : "road.pigSlot.\(direction.rawValue)"
    }

    private func target(_ lane: RoadLane) -> Double {
        lane == .lessons ? map.carSlot : map.pigSlot
    }

    private func vehicle(_ lane: RoadLane) -> Vehicle {
        lane == .lessons ? fox : pig
    }

    private func update(_ lane: RoadLane, _ change: (inout Vehicle) -> Void) {
        if lane == .lessons { change(&fox) } else { change(&pig) }
    }

    var body: some View {
        GeometryReader { proxy in
            let geometry = RoadGeometry(height: proxy.size.height)
            let chunkCount = geometry.chunkCount(finishSlot: map.finishSlot)
            let pending = Set([fox.pendingStopID, pig.pendingStopID].compactMap { $0 })

            let scroller = RoadScroller(
                driver: scrollDriver,
                geometry: geometry,
                viewport: proxy.size.width,
                contentWidth: geometry.totalWidth(finishSlot: map.finishSlot),
                anchor: Self.carAnchor
            )
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    // Landschaft: bewusst kein LazyHStack — nach weiten Sprüngen ließ er
                    // Abschnitte leer. Welche sichtbar sind, folgt aus der Scroll-Position.
                    HStack(spacing: 0) {
                        ForEach(0..<chunkCount, id: \.self) { chunk in
                            if visibleChunks.contains(chunk) {
                                RoadChunkCanvas(
                                    chunk: chunk,
                                    geometry: geometry,
                                    map: map,
                                    direction: direction,
                                    paintedSlot: fox.painted,
                                    paintedPigSlot: pig.painted,
                                    night: colorScheme == .dark
                                )
                                .frame(width: geometry.chunkWidth, height: geometry.height)
                            } else {
                                Color.clear.frame(width: geometry.chunkWidth, height: geometry.height)
                            }
                        }
                    }

                    // Halte, Tore, Ziellinien — durchsichtig, damit nichts am Abschnittsrand verschwindet.
                    HStack(spacing: 0) {
                        ForEach(0..<chunkCount, id: \.self) { chunk in
                            if visibleChunks.contains(chunk) {
                                RoadChunkStops(
                                    chunk: chunk,
                                    geometry: geometry,
                                    map: map,
                                    direction: direction,
                                    pendingStopIDs: pending,
                                    selectedStopID: selectedStopID,
                                    onTap: onTap
                                )
                                .frame(width: geometry.chunkWidth, height: geometry.height)
                            } else {
                                Color.clear.frame(width: geometry.chunkWidth, height: geometry.height)
                            }
                        }
                    }
                }
                .frame(
                    width: geometry.totalWidth(finishSlot: map.finishSlot),
                    height: geometry.height,
                    alignment: .leading
                )
                .clipped()
                .background {
                    ScrollViewFinder { scrollView in
                        // Die Scroll-Position bestimmt, welche Abschnitte gezeichnet werden.
                        scrollDriver.onOffsetChange = { offset in
                            let width = geometry.chunkWidth
                            let first = Int((offset / width).rounded(.down)) - 1
                            let last = Int(((offset + proxy.size.width) / width).rounded(.down)) + 1
                            let range = max(0, first)...max(0, min(chunkCount - 1, last))
                            if range != visibleChunks { visibleChunks = range }
                            refreshOffscreen()
                        }
                        scrollDriver.scrollView = scrollView
                        // Erste Positionierung, sobald die Scroll-Ansicht greifbar ist.
                        scroller.jump(to: fox.shown ?? map.carSlot, keeping: pig.shown ?? map.pigSlot)
                    }
                }
                .overlay(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        CarOnRoad(
                            progress: pig.shown ?? map.pigSlot,
                            geometry: geometry,
                            lane: .grammar,
                            isDriving: pig.driving,
                            mood: pig.mood
                        )
                        CarOnRoad(
                            progress: fox.shown ?? map.carSlot,
                            geometry: geometry,
                            lane: .lessons,
                            isDriving: fox.driving,
                            mood: fox.mood
                        )
                    }
                    .allowsHitTesting(false)
                }
            }
            .overlay {
                offscreenBadges(geometry: geometry, viewport: proxy.size, scroller: scroller)
            }
            .onAppear { setUp(scroller) }
            // Praline zuerst: Kommt sie ins Ziel, fährt Filou danach weiter.
            .onChange(of: map.pigSlot) { _, _ in
                markPending(.grammar)
                driveIfNeeded(.grammar, scroller)
            }
            .onChange(of: map.carSlot) { _, _ in
                markPending(.lessons)
                driveIfNeeded(.lessons, scroller)
            }
            .onChange(of: isCovered) { _, _ in
                driveIfNeeded(.grammar, scroller)
                driveIfNeeded(.lessons, scroller)
            }
            .onChange(of: jumpToCar) { _, _ in
                scroller.scroll(to: fox.shown ?? map.carSlot, keeping: pig.shown ?? map.pigSlot, duration: 0.5)
            }
            .onChange(of: jumpToPig) { _, _ in
                scroller.scroll(to: pig.shown ?? map.pigSlot, keeping: fox.shown ?? map.carSlot, duration: 0.5)
            }
        }
        .background { SkyView(night: colorScheme == .dark) }
        .overlay { ConfettiView(trigger: arrivalBurst, count: 60, duration: 2.6) }
        .clipped()
    }

    // MARK: - Pfeile am Rand

    @ViewBuilder
    private func offscreenBadges(geometry: RoadGeometry, viewport: CGSize, scroller: RoadScroller) -> some View {
        ZStack {
            if let side = foxOffscreen {
                let slot = fox.shown ?? map.carSlot
                OffscreenBadge(member: .filou, side: side, detail: nil, color: Theme.fox) {
                    scroller.scroll(to: slot, keeping: pig.shown ?? map.pigSlot, duration: 0.5)
                }
                .position(
                    x: side == .leading ? 74 : viewport.width - 74,
                    y: geometry.point(slot).y - 30
                )
                .transition(.scale.combined(with: .opacity))
            }
            if let side = pigOffscreen {
                let slot = pig.shown ?? map.pigSlot
                OffscreenBadge(member: .praline, side: side, detail: pigGapText, color: Theme.grammar) {
                    scroller.scroll(to: slot, keeping: fox.shown ?? map.carSlot, duration: 0.5)
                }
                .position(
                    x: side == .leading ? 82 : viewport.width - 82,
                    // Mitte zwischen Filous Beschriftungen und Pralines Stationen.
                    y: (geometry.point(slot).y + 80 + geometry.point(slot, lane: .grammar).y - 30) / 2
                )
                .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: foxOffscreen)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: pigOffscreen)
    }

    /// Wie viele Stationen Praline noch bis zu Filou vor sich hat.
    private var pigGapText: String? {
        let open = map.grammarStops.filter {
            $0.state != .completed && $0.slot > map.pigSlot && $0.slot < map.carSlot + RoadMap.parkingOffset
        }.count
        guard open > 0 else { return nil }
        return open == 1
            ? String(localized: "1 Station zurück")
            : String(localized: "\(open) Stationen zurück")
    }

    /// Prüft, ob die Autos gerade außerhalb des sichtbaren Ausschnitts stehen.
    private func refreshOffscreen() {
        guard let scrollView = scrollDriver.scrollView else { return }
        let left = scrollView.contentOffset.x
        let right = left + scrollView.bounds.width
        let geometry = RoadGeometry(height: 1)
        func side(_ slot: Double) -> HorizontalEdge? {
            let x = geometry.x(slot)
            if x < left + 24 { return .leading }
            if x > right - 24 { return .trailing }
            return nil
        }
        let foxSide = side(fox.shown ?? map.carSlot)
        let pigSide = side(pig.shown ?? map.pigSlot)
        if foxSide != foxOffscreen { foxOffscreen = foxSide }
        if pigSide != pigOffscreen { pigOffscreen = pigSide }
    }

    // MARK: - Fahrt

    private func setUp(_ scroller: RoadScroller) {
        guard fox.shown == nil else { return }
        for lane in [RoadLane.lessons, .grammar] {
            let target = target(lane)
            let stored = UserDefaults.standard.object(forKey: storageKey(lane)) as? Double
            // Liegt die gemerkte Position hinter dem Ziel, wird die Fahrt nachgeholt.
            let start = stored.flatMap { $0 < target && $0 >= RoadPainter.roadStart ? $0 : nil } ?? target
            update(lane) {
                $0.shown = start
                $0.painted = start
            }
            UserDefaults.standard.set(start, forKey: storageKey(lane))
            markPending(lane)
        }
        DispatchQueue.main.async {
            scroller.jump(to: fox.shown ?? map.carSlot, keeping: pig.shown ?? map.pigSlot)
            refreshOffscreen()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            driveIfNeeded(.grammar, scroller)
            driveIfNeeded(.lessons, scroller)
        }
        #if DEBUG
        // Dev-Flag `--demo-slot <n>`: Karte an eine Stelle der Strecke schieben (Screenshots).
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "--demo-slot"), arguments.indices.contains(index + 1),
           let slot = Double(arguments[index + 1]) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { scroller.jump(to: slot) }
        }
        #endif
    }

    /// Solange das Auto noch unterwegs ist, bleibt der neue Halt verschlossen.
    private func markPending(_ lane: RoadLane) {
        let current = vehicle(lane)
        guard let shown = current.shown, shown < target(lane) - 0.001, !reduceMotion else {
            if !current.driving { update(lane) { $0.pendingStopID = nil } }
            return
        }
        let id = lane == .lessons
            ? map.currentStopIndex.map { map.stops[$0].id }
            : map.pigStopIndex.map { map.grammarStops[$0].id }
        update(lane) { $0.pendingStopID = id }
    }

    private func driveIfNeeded(_ lane: RoadLane, _ scroller: RoadScroller) {
        let current = vehicle(lane)
        let other = vehicle(lane == .lessons ? .grammar : .lessons)
        guard let shown = current.shown, !isCovered, !current.driving else { return }
        // Nie beide gleichzeitig — die Karte kann nur einem Auto folgen.
        guard !other.driving else { return }
        let target = target(lane)
        guard abs(target - shown) > 0.001 else { return }

        // Rückwärts (Fortschritt zurückgesetzt) oder reduzierte Bewegung: springen.
        if target < shown || reduceMotion {
            update(lane) {
                $0.shown = target
                $0.painted = target
                $0.pendingStopID = nil
            }
            UserDefaults.standard.set(target, forKey: storageKey(lane))
            if lane == .lessons { scroller.jump(to: target, keeping: other.shown) }
            refreshOffscreen()
            return
        }

        update(lane) {
            $0.driving = true
            $0.mood = .happy
        }
        markPending(lane)
        // Erst das Auto ins Bild holen, dann losfahren — die Karte fährt mit und
        // behält das andere Auto im Bild, solange beide hineinpassen.
        scroller.scroll(to: shown, keeping: other.shown, duration: 0.45)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            SoundFX.play(.engine)
            let duration = min(3.4, 1.4 + 0.45 * (target - shown))
            scroller.scroll(to: target, keeping: other.shown, duration: duration)
            withAnimation(.easeInOut(duration: duration)) {
                update(lane) { $0.shown = target }
            } completion: {
                arrive(lane, at: target, scroller)
            }
        }
    }

    private func arrive(_ lane: RoadLane, at target: Double, _ scroller: RoadScroller) {
        UserDefaults.standard.set(target, forKey: storageKey(lane))
        update(lane) { $0.driving = false }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
            update(lane) {
                $0.pendingStopID = nil
                $0.painted = target
            }
        }
        update(lane) { $0.mood = .cheer }
        arrivalBurst += 1
        SoundFX.play(.unlock)
        Haptics.celebrate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            if !vehicle(lane).driving { update(lane) { $0.mood = .idle } }
        }
        refreshOffscreen()
        // Falls sich das Ziel währenddessen noch einmal verschoben hat …
        if abs(self.target(lane) - target) > 0.001 {
            driveIfNeeded(lane, scroller)
        }
        // … und das andere Auto vielleicht auf das Ende dieser Fahrt gewartet hat.
        driveIfNeeded(lane == .lessons ? .grammar : .lessons, scroller)
    }
}

// MARK: - Scroll-Steuerung


/// Bewegt die Karte pixelgenau — auch über mehrere Sekunden, synchron zur Fahrt.
/// `ScrollViewReader` kann nur zu Views springen, nicht zu einer Position.
@MainActor
final class RoadScrollDriver: NSObject {
    /// Meldet jede Änderung der Scroll-Position (Wischen, Sprung, Fahrt).
    var onOffsetChange: ((CGFloat) -> Void)?
    weak var scrollView: UIScrollView? {
        didSet {
            observation = scrollView?.observe(\.contentOffset, options: [.initial, .new]) { [weak self] view, _ in
                let offset = view.contentOffset.x
                MainActor.assumeIsolated { self?.onOffsetChange?(offset) }
            }
        }
    }
    private var observation: NSKeyValueObservation?
    private var link: CADisplayLink?
    private var from: CGFloat = 0
    private var to: CGFloat = 0
    private var startTime: CFTimeInterval = 0
    private var duration: Double = 0

    func set(_ x: CGFloat) {
        stop()
        scrollView?.contentOffset.x = x
    }

    func animate(to x: CGFloat, duration: Double) {
        guard let scrollView else { return }
        stop()
        from = scrollView.contentOffset.x
        to = x
        guard abs(to - from) > 0.5 else { return }
        self.duration = duration
        startTime = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(step))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func step() {
        // Wischt der Nutzer selbst, hat er Vorrang.
        guard let scrollView, !scrollView.isTracking else { return stop() }
        let t = min(1, (CACurrentMediaTime() - startTime) / duration)
        let eased = t * t * (3 - 2 * t)
        scrollView.contentOffset.x = from + (to - from) * eased
        if t >= 1 { stop() }
    }
}

/// Rechnet Straßenplätze in Scroll-Positionen um.
@MainActor
private struct RoadScroller {
    let driver: RoadScrollDriver
    let geometry: RoadGeometry
    let viewport: CGFloat
    let contentWidth: CGFloat
    let anchor: CGFloat

    /// Scroll-Position für einen Platz bei `anchor`. Mit `other` wird so weit
    /// nachgeschoben, dass auch das zweite Auto im Bild bleibt — sofern beide passen.
    private func offset(for slot: Double, keeping other: Double? = nil) -> CGFloat {
        var x = geometry.x(slot) - viewport * anchor
        if let other {
            let low = min(geometry.x(slot), geometry.x(other))
            let high = max(geometry.x(slot), geometry.x(other))
            if high - low <= viewport * 0.7 {
                x = min(max(x, high - viewport * 0.85), low - viewport * 0.15)
            }
        }
        return min(max(0, x), max(0, contentWidth - viewport))
    }

    func jump(to slot: Double, keeping other: Double? = nil) {
        driver.set(offset(for: slot, keeping: other))
    }

    func scroll(to slot: Double, keeping other: Double? = nil, duration: Double) {
        driver.animate(to: offset(for: slot, keeping: other), duration: duration)
    }
}

/// Findet die `UIScrollView` hinter der SwiftUI-`ScrollView`.
private struct ScrollViewFinder: UIViewRepresentable {
    let onFind: (UIScrollView) -> Void

    func makeUIView(context: Context) -> FinderView {
        let view = FinderView()
        view.isUserInteractionEnabled = false
        view.onFind = onFind
        return view
    }

    func updateUIView(_ view: FinderView, context: Context) {
        view.onFind = onFind
    }

    final class FinderView: UIView {
        var onFind: ((UIScrollView) -> Void)?
        private var found = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, !found else { return }
            var ancestor = superview
            while let current = ancestor {
                if let scrollView = current as? UIScrollView {
                    found = true
                    DispatchQueue.main.async { [onFind] in onFind?(scrollView) }
                    return
                }
                ancestor = current.superview
            }
        }
    }
}

// MARK: - Auto auf der Straße

/// Positioniert das Auto entlang der Kurve. `Animatable`, damit es beim Fahren
/// jeden Zwischenpunkt der Straße abfährt statt geradlinig zu gleiten.
private struct CarOnRoad: View, Animatable {
    var progress: Double
    let geometry: RoadGeometry
    var lane: RoadLane = .lessons
    let isDriving: Bool
    let mood: FoxMood

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private var width: CGFloat { lane == .lessons ? 104 : 90 }

    var body: some View {
        let point = geometry.point(progress, lane: lane)
        let scale = width / FoxPainter.carSize.width
        let height = FoxPainter.carSize.height * scale
        // Gefahrene Strecke → Raddrehung.
        let rotation = progress * Double(geometry.spacing) / Double(FoxPainter.wheelRadius * scale)

        FoxCarView(
            mood: mood,
            wheelRotation: rotation,
            isDriving: isDriving,
            bodyColor: lane == .lessons ? RaceColors.foxCar : RaceColors.pigCar,
            driver: lane == .lessons ? .filou : .praline,
            size: width
        )
        .rotationEffect(.radians(geometry.angle(progress, lane: lane)))
        .position(x: point.x, y: point.y + (lane == .lessons ? 13 : 10) - height / 2)
    }
}

// MARK: - Kartenabschnitt

/// Landschaft und beide Straßen eines Abschnitts.
private struct RoadChunkCanvas: View {
    let chunk: Int
    let geometry: RoadGeometry
    let map: RoadMap
    let direction: CourseDirection
    let paintedSlot: Double
    let paintedPigSlot: Double
    let night: Bool

    var body: some View {
        let input = RoadPainter.Input(
            chunk: chunk,
            geometry: geometry,
            gates: map.gates,
            finishSlot: map.finishSlot,
            direction: direction,
            paintedSlot: paintedSlot,
            paintedPigSlot: paintedPigSlot,
            night: night
        )
        Canvas { context, size in
            RoadPainter.drawChunk(context, size: size, input: input)
        }
        .accessibilityHidden(true)
    }
}

/// Halte, Tore und Ziellinien eines Abschnitts (ohne eigenen Hintergrund).
private struct RoadChunkStops: View {
    let chunk: Int
    let geometry: RoadGeometry
    let map: RoadMap
    let direction: CourseDirection
    let pendingStopIDs: Set<String>
    let selectedStopID: String?
    let onTap: (RoadStop) -> Void

    var body: some View {
        let range = geometry.slotRange(chunk: chunk)
        let originX = CGFloat(chunk) * geometry.chunkWidth

        ZStack(alignment: .topLeading) {
            Color.clear

            ForEach(map.gates.filter { range.contains($0.slot) }) { gate in
                let point = geometry.point(gate.slot)
                GateView(level: gate.level)
                    .position(x: point.x - originX, y: point.y - 44)
                    .accessibilityHidden(true)
            }

            ForEach(map.goals.filter { range.contains($0.slot) }) { goal in
                let top = geometry.point(goal.slot).y
                let bottom = geometry.point(goal.slot, lane: .grammar).y
                GoalLineView(goal: goal, height: bottom - top)
                    .position(x: geometry.x(goal.slot) - originX, y: (top + bottom) / 2)
            }

            ForEach(map.grammarStops.filter { range.contains($0.slot) }) { stop in
                let point = geometry.point(stop.slot, lane: .grammar)
                StopView(
                    stop: stop,
                    isPending: pendingStopIDs.contains(stop.id),
                    isSelected: stop.id == selectedStopID,
                    direction: direction,
                    onTap: { onTap(stop) }
                )
                .position(x: point.x - originX, y: point.y)
            }

            ForEach(map.stops.filter { range.contains($0.slot) }) { stop in
                let point = geometry.point(stop.slot)
                StopView(
                    stop: stop,
                    isPending: pendingStopIDs.contains(stop.id),
                    isSelected: stop.id == selectedStopID,
                    direction: direction,
                    onTap: { onTap(stop) }
                )
                .position(x: point.x - originX, y: point.y)
            }

            if range.contains(map.finishSlot) {
                let point = geometry.point(map.finishSlot)
                FinishView(direction: direction)
                    .position(x: point.x - originX, y: point.y - 6)
                let pigPoint = geometry.point(map.finishSlot, lane: .grammar)
                IconBadge(systemName: "flag.checkered", color: Theme.grammar, size: 40)
                    .overlay { Circle().strokeBorder(Theme.ink, lineWidth: 2).padding(.bottom, 3) }
                    .position(x: pigPoint.x - originX, y: pigPoint.y - 4)
                    .accessibilityHidden(true)
            }
        }
    }
}

// MARK: - Halt

private struct StopView: View {
    let stop: RoadStop
    let isPending: Bool
    let isSelected: Bool
    let direction: CourseDirection
    let onTap: () -> Void

    @State private var shakes = 0

    /// Bis das Auto ankommt, zeigt sich der neue Halt noch verschlossen.
    private var state: RoadStop.State { isPending ? .locked : stop.state }

    /// Lektion erledigt, aber nicht zu 100 % — gelb, bis sie fehlerfrei gelingt.
    private var needsPolish: Bool {
        if case .lesson = stop.kind, state == .completed, !stop.perfect { return true }
        return false
    }

    private var size: CGFloat {
        switch stop.kind {
        case .lesson: return stop.isCheckpoint ? 76 : 64
        case .challenge: return 56
        case .exam: return 72
        case .grammar: return 48
        }
    }

    private var face: Color {
        switch state {
        case .locked: return Theme.locked
        case .completed:
            if case .exam = stop.kind { return Theme.success }
            if case .grammar = stop.kind { return Theme.grammar }
            if needsPolish { return Theme.sun }
            return Theme.levelColor(stop.level)
        case .current, .open:
            if case .exam = stop.kind { return Theme.sun }
            if case .grammar = stop.kind { return Theme.grammar }
            return Theme.levelColor(stop.level)
        }
    }

    private var icon: String {
        switch (stop.kind, state) {
        case (_, .locked): return "lock.fill"
        case (.lesson, .completed) where stop.isCheckpoint && stop.perfect: return "envelope.fill"
        case (.lesson, _) where stop.isCheckpoint && state != .completed: return "person.2.fill"
        case (.lesson, .completed): return stop.perfect ? "checkmark" : "arrow.counterclockwise"
        case (.lesson, _): return "play.fill"
        case (.challenge, .completed): return "star.fill"
        case (.challenge, _): return "puzzlepiece.extension.fill"
        case (.exam, .completed): return "checkmark.seal.fill"
        case (.exam, _): return "seal.fill"
        case (.grammar, .completed): return stop.needsRefresh ? "arrow.triangle.2.circlepath" : "checkmark"
        case (.grammar, _): return "pencil"
        }
    }

    private var title: String {
        switch stop.kind {
        case .lesson(let lesson): return lesson.isCheckpoint ? String(localized: "Treffpunkt") : lesson.title
        case .challenge(let chapter): return chapter.title
        case .exam(let exam): return String(localized: "Prüfung \(exam.level.rawValue)")
        case .grammar(let rule): return rule.title
        }
    }

    private var accessibilityState: String {
        if needsPolish {
            if let points = stop.points { return String(localized: "abgeschlossen, \(points) von 100 Punkten") }
            return String(localized: "abgeschlossen, noch nicht fehlerfrei")
        }
        if stop.needsRefresh { return String(localized: "geschafft, Zeit zum Auffrischen") }
        switch state {
        case .completed: return String(localized: "abgeschlossen")
        case .current: return String(localized: "als Nächstes")
        case .open: return String(localized: "offen")
        case .locked: return String(localized: "gesperrt")
        }
    }

    var body: some View {
        Button {
            if state == .locked {
                shakes += 1
                Haptics.wrong()
            } else {
                SoundFX.play(.pop)
            }
            onTap()
        } label: {
            if needsPolish, let points = stop.points {
                // Schon gespielt, aber nicht fehlerfrei: die beste Punktzahl statt des Hakens.
                Text(verbatim: "\(points)")
                    .font(.system(size: size * 0.38, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
            } else {
                Image(systemName: icon)
                    .font(.system(size: size * 0.4, weight: .black))
                    .foregroundStyle(state == .locked ? Color.secondary : (needsPolish ? Theme.ink : .white))
                    .contentTransition(.symbolEffect(.replace))
            }
        }
        .buttonStyle(StopButtonStyle(
            face: face,
            edge: state == .locked ? Theme.lockedEdge : face.edge,
            size: size,
            ring: ringColor
        ))
        .overlay(alignment: .topTrailing) {
            if stop.needsRefresh, state == .completed {
                // Meldet sich nach einer Weile wieder — geschafft bleibt sie trotzdem.
                Image(systemName: "clock.fill")
                    .font(.system(size: 11, weight: .black))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 22, height: 22)
                    .background(Theme.sun, in: Circle())
                    .overlay { Circle().strokeBorder(Theme.ink, lineWidth: 2) }
                    .offset(x: 7, y: -7)
                    .bounceIn()
                    .allowsHitTesting(false)
            }
        }
        .background {
            if state == .current {
                Circle()
                    .stroke(face.opacity(0.45), lineWidth: 6)
                    .frame(width: size + 22, height: size + 22)
                    .pulse(scale: 1.14)
            }
        }
        .scaleEffect(isSelected ? 1.1 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: isSelected)
        .pop(trigger: state, scale: 1.3)
        .shake(trigger: shakes)
        .overlay(alignment: .bottom) {
            // Lektionen ohne Infofeld — Titel und Stand zeigt die Karte beim Antippen.
            // (Ausblenden statt `if`: sonst greift die Ausrichtung unter dem Kreis nicht.)
            label
                .fixedSize()
                .alignmentGuide(.bottom) { $0[.top] - 8 }
                .opacity(stop.isLesson && !stop.isCheckpoint ? 0 : 1)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
            topDecoration
                .fixedSize()
                .alignmentGuide(.top) { $0[.bottom] + 12 }
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(title), \(accessibilityState)"))
        .accessibilityAddTraits(.isButton)
    }

    private var ringColor: Color? {
        switch stop.kind {
        case .exam: return state == .locked ? nil : .white
        case .challenge: return state == .locked ? nil : Theme.sun
        case .lesson, .grammar: return state == .current ? .white : nil
        }
    }

    private var label: some View {
        VStack(spacing: 2) {
            if stop.stars > 0, state == .completed {
                HStack(spacing: 1) {
                    ForEach(0..<3, id: \.self) { index in
                        Image(systemName: "star.fill")
                            .font(.system(size: 10, weight: .black))
                            .foregroundStyle(index < stop.stars ? Theme.sun : Theme.surfaceEdge)
                    }
                }
            }
            Text(title)
                .font(.caption2.weight(.heavy))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .foregroundStyle(state == .locked ? Color.secondary : Color.primary)
        }
        .frame(maxWidth: stop.lane == .grammar ? 104 : 122)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            Theme.surface.opacity(state == .locked ? 0.7 : 0.94),
            in: RoundedRectangle(cornerRadius: 10, style: .continuous)
        )
    }

    @ViewBuilder
    private var topDecoration: some View {
        VStack(spacing: 6) {
            if let unit = stop.unitStart {
                UnitSign(unit: unit)
            }
            if stop.isCheckpoint {
                // Beide Straßen kommen hier zusammen.
                HStack(spacing: -4) {
                    CastHead(member: .filou, mood: state == .locked ? .idle : .happy, size: 34)
                    CastHead(member: .praline, mood: state == .locked ? .idle : .happy, size: 34)
                }
                .opacity(state == .locked ? 0.65 : 1)
            }
            if state == .current, stop.lane == .lessons {
                SpeechBubble(text: direction == .german ? "Los geht's!" : "C'est parti !")
                    .pulse(scale: 1.07)
            }
        }
    }
}

private struct StopButtonStyle: ButtonStyle {
    let face: Color
    let edge: Color
    let size: CGFloat
    let ring: Color?

    func makeBody(configuration: Configuration) -> some View {
        let depth: CGFloat = 6
        configuration.label
            .frame(width: size, height: size)
            .background {
                ZStack {
                    Circle().fill(face)
                    // Glanz oben links
                    Circle()
                        .trim(from: 0.55, to: 0.8)
                        .stroke(.white.opacity(0.35), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .padding(8)
                    if let ring {
                        Circle().strokeBorder(ring, lineWidth: 3.5)
                    }
                    Circle().strokeBorder(Theme.ink, lineWidth: 2.5)
                }
            }
            .offset(y: configuration.isPressed ? depth : 0)
            .background {
                ZStack {
                    Circle().fill(edge)
                    Circle().strokeBorder(Theme.ink, lineWidth: 2.5)
                }
                .offset(y: depth)
            }
            .contentShape(Circle())
            .animation(.spring(response: 0.16, dampingFraction: 0.6), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { Haptics.tap() }
            }
    }
}

// MARK: - Schilder

/// Wegweiser am Beginn einer Einheit.
private struct UnitSign: View {
    let unit: CourseUnit

    private var parts: [String] {
        unit.title.components(separatedBy: " — ")
    }

    var body: some View {
        let color = Theme.levelColor(unit.level)
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: unit.icon ?? "book.fill")
                    .font(.footnote.weight(.black))
                VStack(alignment: .leading, spacing: 0) {
                    Text(parts.first ?? unit.title)
                        .font(.caption.weight(.black))
                    if parts.count > 1 {
                        Text(parts[1])
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .opacity(0.9)
                    }
                }
                .lineLimit(1)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: 190)
            .fixedSize()
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color.edge).offset(y: 3)
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(color)
                    RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.ink, lineWidth: 2)
                }
            }
            Rectangle()
                .fill(Theme.ink)
                .frame(width: 4, height: 12)
                .padding(.top, 3)
        }
    }
}

/// Sprechblase über dem aktuellen Halt.
private struct SpeechBubble: View {
    let text: String

    var body: some View {
        VStack(spacing: -1) {
            Text(text)
                .font(.caption.weight(.black))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white)
                        RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.ink, lineWidth: 2)
                    }
                }
            BubbleTail()
                .fill(.white)
                .overlay { BubbleTail().stroke(Theme.ink, style: StrokeStyle(lineWidth: 2, lineJoin: .round)) }
                .frame(width: 14, height: 8)
        }
    }
}

private struct BubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}

/// Tor am Beginn eines Niveaus — das Auto fährt hindurch.
private struct GateView: View {
    let level: CEFRLevel

    var body: some View {
        let color = Theme.levelColor(level)
        ZStack(alignment: .top) {
            HStack(spacing: 78) {
                post
                post
            }
            .padding(.top, 20)

            VStack(spacing: -2) {
                Text(level.rawValue)
                    .font(.system(size: 22, weight: .black, design: .rounded))
                Text(level.subtitle)
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .frame(width: 112, height: 46)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color.edge).offset(y: 4)
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(color)
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.ink, lineWidth: 2.5)
                }
            }
        }
        .frame(width: 120, height: 124, alignment: .top)
    }

    private var post: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(Theme.surface)
            .overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.ink, lineWidth: 2.5) }
            .frame(width: 10, height: 104)
    }
}

/// Zielflagge am Ende der Strecke.
private struct FinishView: View {
    let direction: CourseDirection

    var body: some View {
        IconBadge(systemName: "flag.checkered", color: Theme.sun, size: 60)
            .overlay { Circle().strokeBorder(Theme.ink, lineWidth: 2.5).padding(.bottom, 3) }
            .overlay(alignment: .bottom) {
                Text(direction == .german ? "Gute Reise !" : "Bonne route !")
                    .font(.caption.weight(.black))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.surface.opacity(0.94), in: Capsule())
                    .fixedSize()
                    .alignmentGuide(.bottom) { $0[.top] - 8 }
            }
            .accessibilityElement(children: .combine)
    }
}

/// Ziellinie eines Niveaus: kariertes Band zwischen beiden Straßen, in der Mitte
/// ein Schild, wer schon angekommen ist.
private struct GoalLineView: View {
    let goal: LevelGoal
    let height: CGFloat

    var body: some View {
        ZStack {
            CheckeredStripe()
                .frame(width: 10, height: max(0, height))
                .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(Theme.ink, lineWidth: 2) }

            VStack(spacing: 3) {
                Text("Ziel \(goal.level.rawValue)")
                    .font(.caption2.weight(.black))
                    .foregroundStyle(Theme.ink)
                HStack(spacing: 5) {
                    status(.filou, arrived: goal.foxArrived)
                    status(.praline, arrived: goal.pigArrived)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white)
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(goal.finished ? Theme.success : Theme.ink, lineWidth: 2)
                }
            }
            .offset(y: height * 0.12)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(accessibilityText))
    }

    private func status(_ member: CastMember, arrived: Bool) -> some View {
        CastHead(member: member, mood: arrived ? .happy : .thinking, size: 22)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: arrived ? "checkmark.circle.fill" : "hourglass.circle.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(arrived ? Theme.success : Theme.warning)
                    .background(Circle().fill(.white))
                    .offset(x: 3, y: 3)
            }
    }

    private var accessibilityText: String {
        if goal.finished { return String(localized: "Ziel \(goal.level.rawValue): beide angekommen") }
        let fox = goal.foxArrived ? String(localized: "Filou ist da") : String(localized: "Filou fehlt noch")
        let pig = goal.pigArrived ? String(localized: "Praline ist da") : String(localized: "Praline fehlt noch")
        return "Ziel \(goal.level.rawValue): \(fox), \(pig)"
    }
}

/// Schwarz-weiß kariertes Band.
private struct CheckeredStripe: View {
    var body: some View {
        Canvas { context, size in
            let square: CGFloat = 5
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            var row = 0
            var y: CGFloat = 0
            while y < size.height {
                var x: CGFloat = row % 2 == 0 ? 0 : square
                while x < size.width {
                    context.fill(Path(CGRect(x: x, y: y, width: square, height: square)), with: .color(Theme.ink))
                    x += square * 2
                }
                y += square
                row += 1
            }
        }
    }
}

/// Hinweis am Bildschirmrand, wenn ein Auto außer Sicht ist — antippen springt hin.
private struct OffscreenBadge: View {
    let member: CastMember
    let side: HorizontalEdge
    let detail: String?
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if side == .leading {
                    Image(systemName: "chevron.left").font(.caption.weight(.black))
                }
                CastHead(member: member, mood: .wave, size: 26)
                VStack(alignment: .leading, spacing: 0) {
                    Text(member.name)
                        .font(.caption.weight(.black))
                    if let detail {
                        Text(detail)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
                if side == .trailing {
                    Image(systemName: "chevron.right").font(.caption.weight(.black))
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background {
                ZStack {
                    Capsule().fill(.white)
                    Capsule().strokeBorder(color, lineWidth: 2.5)
                }
            }
            .fixedSize()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(side == .leading
            ? String(localized: "\(member.name) ist weiter hinten")
            : String(localized: "\(member.name) ist weiter vorne")))
        .accessibilityHint(Text("Springt zum Auto"))
    }
}

// MARK: - Himmel

/// Stehender Hintergrund hinter der Karte: Verlauf, Sonne/Mond, ziehende Wolken.
/// Weil er nicht mitscrollt, entsteht beim Wischen von selbst Tiefe.
private struct SkyView: View {
    let night: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                draw(context, size: size, time: timeline.date.timeIntervalSinceReferenceDate)
            }
        }
        .accessibilityHidden(true)
    }

    private func draw(_ ctx: GraphicsContext, size: CGSize, time: Double) {
        let top = night ? Color(red: 0.05, green: 0.07, blue: 0.20) : Color(red: 0.42, green: 0.74, blue: 1.0)
        let bottom = night ? Color(red: 0.22, green: 0.24, blue: 0.48) : Color(red: 0.84, green: 0.95, blue: 1.0)
        ctx.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
                Gradient(colors: [top, bottom]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: size.height * 0.5)
            )
        )

        if night {
            var random = SeededGenerator(seed: 42)
            for _ in 0..<40 {
                let x = CGFloat.random(in: 0...size.width, using: &random)
                let y = CGFloat.random(in: 0...(size.height * 0.34), using: &random)
                let phase = Double.random(in: 0...6, using: &random)
                var star = ctx
                star.opacity = 0.45 + 0.4 * sin(time * 1.5 + phase)
                star.fill(Path(ellipseIn: CGRect(x: x, y: y, width: 2.4, height: 2.4)), with: .color(.white))
            }
            let moon = CGRect(x: size.width - 86, y: 22, width: 46, height: 46)
            ctx.fill(Path(ellipseIn: moon), with: .color(Color(red: 1.0, green: 0.96, blue: 0.80)))
            ctx.fill(Path(ellipseIn: moon.offsetBy(dx: -12, dy: -5)), with: .color(top))
        } else {
            let sun = CGRect(x: size.width - 92, y: 18, width: 54, height: 54)
            ctx.fill(Path(ellipseIn: sun.insetBy(dx: -10, dy: -10)), with: .color(Color(red: 1.0, green: 0.90, blue: 0.45).opacity(0.35)))
            ctx.fill(Path(ellipseIn: sun), with: .color(Color(red: 1.0, green: 0.84, blue: 0.28)))
        }

        let clouds: [(x: CGFloat, y: CGFloat, scale: CGFloat, speed: CGFloat)] = [
            (40, 0.06, 1.0, 7), (260, 0.17, 0.75, 4.5), (470, 0.10, 1.2, 6), (640, 0.24, 0.6, 3.5),
        ]
        let span = size.width + 260
        for cloud in clouds {
            let offset = (cloud.x + CGFloat(time.truncatingRemainder(dividingBy: 10_000)) * cloud.speed)
                .truncatingRemainder(dividingBy: span) - 130
            var c = ctx
            c.opacity = night ? 0.18 : 0.92
            c.translateBy(x: offset, y: size.height * cloud.y + 26)
            c.scaleBy(x: cloud.scale, y: cloud.scale)
            var shape = Path()
            shape.addRoundedRect(in: CGRect(x: -44, y: -6, width: 88, height: 22), cornerSize: CGSize(width: 11, height: 11))
            shape.addEllipse(in: CGRect(x: -30, y: -22, width: 34, height: 34))
            shape.addEllipse(in: CGRect(x: -6, y: -32, width: 44, height: 44))
            c.fill(shape, with: .color(.white))
        }
    }
}
