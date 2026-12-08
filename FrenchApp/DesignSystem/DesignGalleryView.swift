import SwiftUI

/// Entwickler-Ansicht (`--mascot-gallery`): alle Stimmungen der Figur und die
/// Bausteine des Design-Systems auf einen Blick — zum visuellen Abgleich.
struct DesignGalleryView: View {
    @State private var confetti = 0
    @State private var shake = 0
    @State private var progress = 0.35
    @State private var driving = false

    private let moods: [(FoxMood, String)] = [
        (.idle, "idle"), (.happy, "happy"), (.oops, "oops"),
        (.cheer, "cheer"), (.thinking, "thinking"), (.wave, "wave"),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 8) {
                    ForEach(moods, id: \.1) { mood, name in
                        VStack(spacing: 2) {
                            FoxView(mood: mood, size: 96)
                            Text(name).font(.caption2.weight(.bold)).foregroundStyle(.secondary)
                        }
                    }
                }

                ForEach([CastMember.mimi, .gaston, .plume, .praline], id: \.self) { member in
                    HStack(spacing: 2) {
                        ForEach([FoxMood.idle, .happy, .oops, .cheer, .thinking, .talking], id: \.self) { mood in
                            CharacterView(member: member, mood: mood, size: 60)
                        }
                    }
                }

                HStack(spacing: 12) {
                    FoxCarView(mood: .idle, isDriving: false, size: 160)
                    FoxCarView(mood: .happy, wheelRotation: driving ? 20 : 0, isDriving: true, size: 160)
                }
                HStack(spacing: 12) {
                    FoxCarView(mood: .idle, isDriving: false, bodyColor: RaceColors.pigCar, driver: .praline, size: 160)
                    FoxCarView(mood: .cheer, wheelRotation: driving ? 20 : 0, isDriving: true,
                               bodyColor: RaceColors.pigCar, driver: .praline, size: 160)
                }

                VStack(spacing: 12) {
                    Button {
                        confetti += 1
                        SoundFX.play(.complete)
                    } label: {
                        Text("Konfetti").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                    }
                    .buttonStyle(.chunky())

                    HStack(spacing: 12) {
                        Button("Richtig") { SoundFX.play(.correct); progress = min(1, progress + 0.2) }
                            .buttonStyle(.chunky(Theme.success))
                        Button("Falsch") { SoundFX.play(.wrong); shake += 1 }
                            .buttonStyle(.chunky(Theme.danger))
                        Button("Zweit") { progress = 0.1 }
                            .buttonStyle(.chunkyOutlined())
                        Button("Aus") {}
                            .buttonStyle(.chunky())
                            .disabled(true)
                    }
                    .shake(trigger: shake)

                    ChunkyProgressBar(value: progress)

                    HStack(spacing: 10) {
                        ForEach([TileState.idle, .selected, .correct, .wrong], id: \.self) { state in
                            Button {} label: {
                                Text("le chat")
                                    .font(.callout.weight(.bold))
                                    .padding(.vertical, 12)
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(OptionTileStyle(state: state))
                        }
                    }

                    HStack(spacing: 12) {
                        ForEach(CEFRLevel.allCases) { level in
                            LevelBadge(level: level)
                        }
                        IconBadge(systemName: "star.fill", color: Theme.sun)
                        IconBadge(systemName: "lock.fill", color: Theme.locked)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Comic-Karte").font(.headline)
                        Text("Weiße Fläche, Kontur, harte Unterkante.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
                }
            }
            .padding()
        }
        .background(Theme.background)
        .overlay { ConfettiView(trigger: confetti) }
        .onAppear {
            withAnimation(.linear(duration: 4).repeatForever(autoreverses: false)) { driving = true }
        }
    }
}

extension TileState: Hashable {}
