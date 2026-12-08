import SwiftUI

// MARK: - Avatar & Fotos

/// Rundes Profilbild — mit Initialen auf Farbverlauf, wenn es kein Foto gibt.
struct ProfileAvatar: View {
    let photoData: Data?
    let initials: String
    var size: CGFloat = 44
    var seed: String = ""
    var isOnline = false

    var body: some View {
        Group {
            if let photoData, let image = UIImage(data: photoData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    ProfileGradient(seed: seed.isEmpty ? initials : seed)
                    Text(initials.isEmpty ? "?" : initials)
                        .font(.system(size: size * 0.38, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(alignment: .bottomTrailing) {
            if isOnline {
                Circle()
                    .fill(Theme.success)
                    .frame(width: size * 0.26, height: size * 0.26)
                    .overlay(Circle().strokeBorder(Theme.surface, lineWidth: max(2, size * 0.05)))
            }
        }
    }
}

extension ProfileAvatar {
    init(profile: CommunityProfile?, size: CGFloat = 44, showsOnline: Bool = false) {
        self.init(
            photoData: profile?.photoData,
            initials: profile?.initials ?? "?",
            size: size,
            seed: profile?.id ?? "",
            isOnline: showsOnline && ActivityLabel.isOnline(profile?.lastActiveAt)
        )
    }
}

/// Weicher Farbverlauf, deterministisch aus einer ID — Platzhalter für
/// Profile ohne Foto.
struct ProfileGradient: View {
    let seed: String

    private var hue: Double {
        var hash: UInt64 = 1469598103934665603
        for byte in seed.utf8 {
            hash = (hash ^ UInt64(byte)) &* 1099511628211
        }
        return Double(hash % 360) / 360
    }

    var body: some View {
        LinearGradient(
            colors: [
                Color(hue: hue, saturation: 0.55, brightness: 0.95),
                Color(hue: (hue + 0.1).truncatingRemainder(dividingBy: 1), saturation: 0.75, brightness: 0.7),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

/// Großes Profilfoto im Bumble-Format (4:5) — oder Platzhalter.
struct ProfilePhotoView: View {
    let data: Data?
    var seed: String
    var initials: String = ""
    var cornerRadius: CGFloat = 24

    var body: some View {
        Color.clear
            .aspectRatio(4 / 5, contentMode: .fit)
            .overlay {
                if let data, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        ProfileGradient(seed: seed)
                        Text(initials)
                            .font(.system(size: 96, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white.opacity(0.9))
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

// MARK: - Chips

/// Chip für Profilangaben; hervorgehoben = Gemeinsamkeit oder Auswahl.
struct InfoChip: View {
    let text: String
    var highlighted = false
    var tint: Color = Theme.accent

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(highlighted ? .white : .primary)
            .background {
                Capsule().fill(highlighted ? tint : Theme.surface)
            }
            .overlay {
                Capsule().strokeBorder(highlighted ? tint.edge : Theme.surfaceEdge, lineWidth: 1.5)
            }
    }
}

/// Antippbarer Auswahl-Chip.
struct SelectableChip: View {
    let text: String
    let isSelected: Bool
    var isDisabled = false
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            HStack(spacing: 4) {
                Text(text)
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.heavy))
                }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? .white : (isDisabled ? .secondary : .primary))
            .background(Capsule().fill(isSelected ? Theme.accent : Theme.surface))
            .overlay(Capsule().strokeBorder(isSelected ? Theme.accent.edge : Theme.surfaceEdge, lineWidth: 1.5))
            .opacity(isDisabled && !isSelected ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled && !isSelected)
    }
}

/// Mehrfachauswahl aus einer Profil-Option, optional mit Obergrenze.
struct MultiOptionPicker<Option: ProfileOption>: View {
    @Binding var selection: [Option]
    var limit: Int?

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(Array(Option.allCases), id: \.self) { option in
                let isSelected = selection.contains(option)
                SelectableChip(
                    text: option.chipText,
                    isSelected: isSelected,
                    isDisabled: limit.map { selection.count >= $0 } ?? false
                ) {
                    if isSelected {
                        selection.removeAll { $0 == option }
                    } else {
                        // Reihenfolge wie im Katalog, nicht wie angetippt.
                        let all = Array(Option.allCases)
                        selection = all.filter { selection.contains($0) || $0 == option }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// Einfachauswahl als Chips — erneutes Antippen hebt die Auswahl auf.
struct SingleOptionPicker<Option: ProfileOption>: View {
    @Binding var selection: Option?

    var body: some View {
        FlowLayout(spacing: 8) {
            ForEach(Array(Option.allCases), id: \.self) { option in
                SelectableChip(text: option.chipText, isSelected: selection == option) {
                    selection = selection == option ? nil : option
                }
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Kleine Bausteine

/// 🇩🇪 → 🇫🇷 · B1 — Muttersprache, Lernsprache und Niveau auf einen Blick.
struct LanguagePairBadge: View {
    let profile: CommunityProfile
    var onDark = false

    var body: some View {
        HStack(spacing: 6) {
            FlagBadge(direction: profile.nativeLanguage.courseFlag, height: 14)
            Image(systemName: "arrow.right")
                .font(.caption2.weight(.heavy))
            FlagBadge(direction: profile.learningLanguage.courseFlag, height: 14)
            if let level = profile.details.learningLevel {
                Text(level.short)
                    .font(.caption.weight(.heavy))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(onDark ? Color.white.opacity(0.25) : Theme.accent.opacity(0.15)))
            }
        }
        .font(.subheadline)
        .foregroundStyle(onDark ? .white : .primary)
    }
}

/// Fortschrittsring + Prozent der Profilstärke.
struct StrengthRing: View {
    let score: Int
    var size: CGFloat = 64

    private var color: Color {
        switch score {
        case ..<40: return Theme.danger
        case ..<70: return Theme.warning
        default: return Theme.success
        }
    }

    var body: some View {
        ZStack {
            ProgressRing(progress: Double(score) / 100, color: color, lineWidth: size * 0.1)
            Text("\(score) %")
                .font(.system(size: size * 0.24, weight: .heavy, design: .rounded))
        }
        .frame(width: size, height: size)
    }
}

/// Sektionstitel in Profil- und Listenansichten.
struct CommunitySectionTitle: View {
    let text: String
    var systemImage: String?

    var body: some View {
        HStack(spacing: 6) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(Theme.accent)
            }
            Text(text)
        }
        .font(.headline)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Kleines „Freunde"-Abzeichen.
struct FriendBadge: View {
    var compact = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "person.2.fill")
            if !compact { Text("Freunde") }
        }
        .font(.caption2.weight(.heavy))
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(Theme.fox))
    }
}

/// Leerzustand mit Filou.
struct CommunityEmptyState: View {
    var mood: FoxMood = .thinking
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            FoxView(mood: mood, size: 96)
            Text(title)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, 36)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity)
    }
}

extension TandemLanguage {
    /// Für die gezeichnete Flagge (`FlagBadge`) — Emoji-Flaggen fehlen in
    /// manchen Umgebungen.
    var courseFlag: CourseDirection {
        self == .german ? .german : .french
    }
}
