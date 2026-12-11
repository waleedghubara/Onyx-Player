import SwiftUI

struct FavoritesView: View {
    @ObservedObject var appState: AppState
    let palette: OnyxPalette

    var body: some View {
        Group {
            if appState.favorites.isEmpty {
                EmptyStateBox(title: "لا توجد عناصر في المفضلة بعد", palette: palette)
            } else {
                List {
                    ForEach(appState.favorites) { fav in
                        Button {
                            appState.openFavorite(fav)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: iconName(for: fav.kind))
                                    .foregroundColor(palette.primary)
                                    .frame(width: 36, height: 36)
                                    .background(palette.surfaceElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(fav.title)
                                        .font(.body.weight(.medium))
                                        .foregroundColor(palette.ivory)
                                    Text(kindLabel(for: fav.kind))
                                        .font(.caption)
                                        .foregroundColor(palette.muted)
                                }
                                Spacer()
                                Image(systemName: fav.kind == .series ? "list.bullet" : "play.fill")
                                    .foregroundColor(palette.primary)
                            }
                        }
                        .listRowBackground(palette.surface)
                    }
                    .onDelete { offsets in
                        appState.favorites.remove(atOffsets: offsets)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("المفضلة")
    }

    private func iconName(for kind: PlaybackMediaKind) -> String {
        switch kind {
        case .live: return "tv"
        case .vod: return "film"
        case .series: return "play.rectangle.on.rectangle"
        }
    }

    private func kindLabel(for kind: PlaybackMediaKind) -> String {
        switch kind {
        case .live: return "بث مباشر"
        case .vod: return "فيلم"
        case .series: return "مسلسل"
        }
    }
}
