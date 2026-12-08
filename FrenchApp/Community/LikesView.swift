import SwiftUI

/// „Likes" — wer ein Tandem mit mir möchte (bei Bumble der „Beeline"),
/// dazu die eigenen offenen Anfragen.
struct LikesView: View {
    let store: CommunityStore

    @State private var detail: CommunityProfile?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        let incoming = store.incomingRequests
        let outgoing = store.outgoingRequests
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !incoming.isEmpty {
                    header(count: incoming.count)
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(incoming) { match in
                            if let partner = store.partner(for: match) {
                                LikeCard(
                                    match: match,
                                    partner: partner,
                                    compatibility: store.compatibility(with: partner),
                                    onOpen: { detail = partner },
                                    onAccept: { Task { await store.accept(match) } },
                                    onDecline: { Task { await store.dismiss(match) } }
                                )
                            }
                        }
                    }
                } else if store.hasLoaded {
                    CommunityEmptyState(
                        mood: .wave,
                        title: "Noch keine Likes",
                        text: "Wenn dich jemand für ein Tandem anfragt, siehst du es hier. Ein vollständiges Profil mit Fotos und Prompts bekommt deutlich mehr Anfragen."
                    )
                }

                if !outgoing.isEmpty {
                    CommunitySectionTitle(text: "Deine offenen Anfragen", systemImage: "paperplane.fill")
                        .padding(.top, 6)
                    ForEach(outgoing) { match in
                        if let partner = store.partner(for: match) {
                            outgoingRow(match, partner: partner)
                        }
                    }
                }
            }
            .padding()
        }
        .refreshable { await store.reload() }
        .sheet(item: $detail) { profile in
            ProfileDetailView(store: store, profile: profile)
        }
    }

    private func header(count: Int) -> some View {
        HStack(spacing: 12) {
            CharacterView(member: .mimi, mood: .happy, size: 58)
            VStack(alignment: .leading, spacing: 2) {
                Text(count == 1 ? "1 Person möchte ein Tandem mit dir" : "\(count) Personen möchten ein Tandem mit dir")
                    .font(.headline)
                Text("Nimm an, und ihr könnt sofort schreiben.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(ComicPanel(fill: Theme.sun.opacity(0.18), edge: Theme.sun.edge.opacity(0.5)))
    }

    private func outgoingRow(_ match: TandemMatch, partner: CommunityProfile) -> some View {
        HStack(spacing: 12) {
            ProfileAvatar(profile: partner, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(partner.nameAndAge)
                    .font(.body.weight(.semibold))
                Text("Angefragt \(match.createdAt.formatted(.relative(presentation: .named)))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Zurückziehen") {
                Task { await store.dismiss(match) }
            }
            .font(.caption.weight(.bold))
            .buttonStyle(.chunkyOutlined(Theme.danger))
        }
        .padding(12)
        .background(ComicPanel(radius: Theme.tileRadius))
        .contentShape(Rectangle())
        .onTapGesture { detail = partner }
    }
}

/// Kachel einer eingehenden Anfrage: Foto, Name, ggf. Nachricht, ✕ / ✓.
struct LikeCard: View {
    let match: TandemMatch
    let partner: CommunityProfile
    let compatibility: Compatibility
    let onOpen: () -> Void
    let onAccept: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            ProfilePhotoView(data: partner.photoData, seed: partner.id, initials: partner.initials, cornerRadius: 0)
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(partner.nameAndAge)
                            .font(.headline.weight(.heavy))
                        LanguagePairBadge(profile: partner, onDark: true)
                            .font(.caption)
                    }
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 4)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                }
                .overlay(alignment: .topTrailing) {
                    if match.note != nil {
                        Image(systemName: "envelope.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(7)
                            .background(Circle().fill(Theme.fox))
                            .padding(8)
                    } else if compatibility.count > 0 {
                        Text("\(compatibility.count) ♥︎")
                            .font(.caption.weight(.heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Theme.success))
                            .padding(8)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture(perform: onOpen)

            if let note = match.note {
                Text(note)
                    .font(.caption)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.top, 8)
            }

            HStack(spacing: 0) {
                Button(action: onDecline) {
                    Image(systemName: "xmark")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(Theme.danger)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                Divider().frame(height: 24)
                Button(action: onAccept) {
                    Image(systemName: "checkmark")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(Theme.success)
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
            }
            .buttonStyle(.plain)
        }
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                .fill(Theme.surfaceEdge)
                .offset(y: Theme.edgeDepth - 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.tileRadius, style: .continuous)
                .strokeBorder(Theme.surfaceEdge, lineWidth: 2)
        )
    }
}
