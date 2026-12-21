import SwiftUI
import SwiftData

// MARK: - Die Postkarte selbst

/// Postkarte einer Einheit: Kulisse der Straße als Bild, darunter der Gruß in der
/// Lernsprache. Die Karte bleibt auch im Dunkelmodus weiß — sie ist aus Papier.
struct PostcardView: View {
    let postcard: PostcardSpec
    let level: CEFRLevel
    let direction: CourseDirection

    private var prop: SceneryProp { SceneryProp(rawValue: postcard.motif) ?? .townhouse }

    /// Gruß in der Lernsprache.
    private var sentence: String {
        direction == .german ? postcard.de : postcard.fr
    }

    private var translation: String {
        direction == .german ? postcard.fr : postcard.de
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            picture
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(sentence)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(translation)
                        .font(.caption)
                        .foregroundStyle(Theme.ink.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                SpeakerButton(
                    speech: SpeechText(text: sentence, language: direction.targetLocaleID),
                    level: level
                )
            }
            Text("— \(postcard.from)")
                .font(.subheadline.italic())
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(10)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.ink.opacity(0.15), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
    }

    // MARK: Bild

    private var picture: some View {
        let theme = SceneryTheme.theme(for: level, direction: direction)
        return Canvas { context, size in
            draw(context, size: size, theme: theme)
        }
        .aspectRatio(3 / 2, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(alignment: .topTrailing) { stamp }
        .accessibilityHidden(true)
    }

    private func draw(_ context: GraphicsContext, size: CGSize, theme: SceneryTheme) {
        let width = size.width
        let height = size.height

        // Taghimmel wie auf der Straße.
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
                Gradient(colors: [
                    Color(red: 0.42, green: 0.74, blue: 1.0),
                    Color(red: 0.84, green: 0.95, blue: 1.0),
                ]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: height * 0.7)
            )
        )

        var far = Path()
        far.move(to: CGPoint(x: 0, y: height))
        far.addLine(to: CGPoint(x: 0, y: height * 0.70))
        far.addCurve(
            to: CGPoint(x: width, y: height * 0.66),
            control1: CGPoint(x: width * 0.3, y: height * 0.56),
            control2: CGPoint(x: width * 0.65, y: height * 0.80)
        )
        far.addLine(to: CGPoint(x: width, y: height))
        far.closeSubpath()
        context.fill(far, with: .color(theme.far))

        var ground = Path()
        ground.move(to: CGPoint(x: 0, y: height))
        ground.addLine(to: CGPoint(x: 0, y: height * 0.86))
        ground.addQuadCurve(
            to: CGPoint(x: width, y: height * 0.84),
            control: CGPoint(x: width * 0.5, y: height * 0.77)
        )
        ground.addLine(to: CGPoint(x: width, y: height))
        ground.closeSubpath()
        context.fill(ground, with: .color(theme.ground))

        // Kulisse in der Mitte: rund 70 % der Bildhöhe, breite Motive höchstens
        // zwei Drittel der Breite (rechts oben klebt die Marke). Boote liegen auf
        // dem Wasser statt auf der Wiese.
        let extent = Self.extent(of: prop)
        let scale = min(height * 0.7 / extent.height, width * 0.66 / extent.width)
        let base = height * (prop == .sailboat ? 0.76 : 0.87)
        RoadPainter.draw(
            prop, context, at: CGPoint(x: width / 2, y: base), scale: scale,
            variant: 0, direction: direction
        )
    }

    /// Ungefähre Größe der Zeichnungen aus `RoadPainter.draw` bei Maßstab 1.
    private static func extent(of prop: SceneryProp) -> CGSize {
        switch prop {
        case .roundTree: return CGSize(width: 32, height: 47)
        case .pine: return CGSize(width: 34, height: 55)
        case .cypress: return CGSize(width: 15, height: 62)
        case .palm: return CGSize(width: 66, height: 74)
        case .bush: return CGSize(width: 38, height: 23)
        case .flowers: return CGSize(width: 28, height: 20)
        case .lavender: return CGSize(width: 30, height: 26)
        case .sunflower: return CGSize(width: 22, height: 45)
        case .lamp: return CGSize(width: 16, height: 63)
        case .vines: return CGSize(width: 46, height: 23)
        case .townhouse: return CGSize(width: 54, height: 66)
        case .cafe: return CGSize(width: 56, height: 58)
        case .stoneHouse: return CGSize(width: 48, height: 44)
        case .chalet: return CGSize(width: 56, height: 44)
        case .timberHouse: return CGSize(width: 50, height: 54)
        case .sailboat: return CGSize(width: 38, height: 42)
        case .parasol: return CGSize(width: 42, height: 45)
        case .mountain: return CGSize(width: 148, height: 98)
        case .church: return CGSize(width: 76, height: 76)
        case .bakery: return CGSize(width: 52, height: 58)
        case .supermarket: return CGSize(width: 64, height: 36)
        case .pharmacy: return CGSize(width: 72, height: 49)
        case .florist: return CGSize(width: 50, height: 56)
        case .postOffice: return CGSize(width: 54, height: 58)
        case .eiffel: return CGSize(width: 54, height: 126)
        case .arcDeTriomphe: return CGSize(width: 66, height: 82)
        case .sacreCoeur: return CGSize(width: 60, height: 99)
        case .pontDuGard: return CGSize(width: 132, height: 66)
        case .windmill: return CGSize(width: 62, height: 76)
        case .summit: return CGSize(width: 184, height: 143)
        case .cableCar: return CGSize(width: 124, height: 112)
        case .lighthouse: return CGSize(width: 18, height: 73)
        case .ferrisWheel: return CGSize(width: 88, height: 96)
        case .castle: return CGSize(width: 94, height: 78)
        case .montSaintMichel: return CGSize(width: 144, height: 118)
        case .tvTower: return CGSize(width: 22, height: 128)
        case .columnGate: return CGSize(width: 74, height: 66)
        case .reichstag: return CGSize(width: 96, height: 62)
        case .cuckooHouse: return CGSize(width: 56, height: 64)
        case .watermill: return CGSize(width: 92, height: 48)
        case .fairytaleCastle: return CGSize(width: 88, height: 110)
        case .holstentor: return CGSize(width: 78, height: 76)
        case .cathedral: return CGSize(width: 62, height: 140)
        }
    }

    private var stamp: some View {
        FlagBadge(direction: direction, height: 18)
            .padding(5)
            .background(Color.white)
            .overlay(
                Rectangle()
                    .strokeBorder(Theme.ink.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
            )
            .rotationEffect(.degrees(4))
            .padding(8)
    }
}

// MARK: - Postkarten-Galerie (Profil)

struct PostcardGalleryView: View {
    @Query private var progress: [LessonProgress]
    @Query private var grammarProgress: [GrammarProgress]
    @Query private var settingsList: [UserSettings]

    private var content: ContentStore { settingsList.first?.content ?? .shared }

    var body: some View {
        let earned = Set(
            ProgressSnapshot(progress: progress, grammar: grammarProgress, content: content)
                .earnedPostcards.map(\.id)
        )

        ScrollView {
            VStack(spacing: 20) {
                ForEach(content.units.filter { $0.postcard != nil }) { unit in
                    if earned.contains(unit.id), let postcard = unit.postcard {
                        VStack(spacing: 12) {
                            PostcardView(postcard: postcard, level: unit.level, direction: content.direction)
                            AIInviteButton(unit: unit, content: content)
                        }
                    } else {
                        lockedPlaceholder(unit)
                    }
                }
            }
            .padding()
        }
        .background(Theme.background)
        .navigationTitle("Postkarten")
    }

    private func lockedPlaceholder(_ unit: CourseUnit) -> some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Theme.locked)
                    .frame(width: 52, height: 52)
                Image(systemName: "lock.fill")
                    .foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text("Postkarte")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                Text("Schaffe den Treffpunkt von „\(unit.title)“.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelBackground(radius: 16)
        .opacity(0.75)
    }
}
