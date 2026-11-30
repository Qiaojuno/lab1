import SwiftUI

/// GamePigeon-style grid of looping game previews. Used by the chat drawer
/// (famMessages) and the host's "Pick today's game" sheet (fam).
struct GameMenuGrid: View {
    let games: [GameID]
    var playedToday: Set<GameID> = []
    let onPick: (GameID) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: HF.Space.s), count: 3)

    var body: some View {
        LazyVGrid(columns: columns, spacing: HF.Space.m) {
            ForEach(games) { id in
                Button { onPick(id) } label: {
                    GameMenuTile(info: GameCatalog.info(id), playedToday: playedToday.contains(id))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// One square: the looping preview on the game's colour, name underneath.
struct GameMenuTile: View {
    let info: GameInfo
    let playedToday: Bool

    var body: some View {
        VStack(spacing: 6) {
            GamePreview(id: info.id, tint: info.tint)
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.black, lineWidth: 3)
                )
                .overlay(alignment: .topTrailing) {
                    if playedToday {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(.white, HF.Palette.success)
                            .padding(6)
                    }
                }
            Text(info.title)
                .font(.system(size: 14, weight: .heavy, design: .rounded))
                .foregroundStyle(HF.Palette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(playedToday ? "\(info.title), played today" : info.title)
        .accessibilityAddTraits(.isButton)
    }
}
