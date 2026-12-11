import SwiftUI

private enum PlayerSection: String, CaseIterable, Identifiable {
    case live = "المباشر"
    case movies = "الأفلام"
    case series = "المسلسلات"
    case search = "البحث"
    case favorites = "المفضلة"
    case settings = "الإعدادات"

    static let iPhoneTabs: [PlayerSection] = [.live, .movies, .series, .favorites, .settings]

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .live: return "dot.radiowaves.left.and.right"
        case .movies: return "film"
        case .series: return "tv"
        case .search: return "magnifyingglass"
        case .favorites: return "heart"
        case .settings: return "gearshape"
        }
    }
}

struct MainShellView: View {
    @ObservedObject var appState: AppState
    let palette: OnyxPalette

    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var selectedSection: PlayerSection? = .live

    var body: some View {
        Group {
            if sizeClass == .regular {
                NavigationSplitView {
                    List(PlayerSection.allCases, selection: $selectedSection) { section in
                        Label(section.rawValue, systemImage: section.systemImage)
                            .foregroundColor(palette.ivory)
                            .tag(section)
                    }
                    .scrollContentBackground(.hidden)
                    .background(palette.surface)
                    .navigationTitle(appState.configStore.config?.tenant?.displayName ?? "Onyx Player")
                } detail: {
                    NavigationStack {
                        sectionView(selectedSection ?? .live)
                    }
                }
            } else {
                TabView(selection: Binding(
                    get: {
                        let current = selectedSection ?? .live
                        return current == .search ? .live : current
                    },
                    set: { selectedSection = $0 }
                )) {
                    ForEach(PlayerSection.iPhoneTabs) { section in
                        NavigationStack {
                            sectionView(section)
                                .toolbar {
                                    ToolbarItem(placement: .navigationBarTrailing) {
                                        NavigationLink {
                                            SearchView(appState: appState, palette: palette)
                                        } label: {
                                            Image(systemName: "magnifyingglass")
                                                .foregroundColor(palette.primary)
                                        }
                                        .accessibilityLabel("البحث")
                                    }
                                }
                        }
                        .tabItem {
                            Label(section.rawValue, systemImage: section.systemImage)
                        }
                        .tag(section)
                    }
                }
                .tint(palette.primary)
            }
        }
        .background(palette.background.ignoresSafeArea())
        .sheet(item: $appState.activeSeriesForSheet) { series in
            SeriesDetailSheet(series: series, appState: appState, palette: palette)
                .environment(\.layoutDirection, .rightToLeft)
        }
    }

    @ViewBuilder
    private func sectionView(_ section: PlayerSection) -> some View {
        switch section {
        case .live:
            LiveChannelsView(appState: appState, palette: palette)
        case .movies:
            VodCatalogView(appState: appState, palette: palette)
        case .series:
            SeriesCatalogView(appState: appState, palette: palette)
        case .search:
            SearchView(appState: appState, palette: palette)
        case .favorites:
            FavoritesView(appState: appState, palette: palette)
        case .settings:
            SettingsView(appState: appState, palette: palette)
        }
    }
}
