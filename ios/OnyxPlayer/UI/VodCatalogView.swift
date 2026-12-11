import SwiftUI

struct VodCatalogView: View {
    @ObservedObject var appState: AppState
    let palette: OnyxPalette

    @State private var selectedCategoryId: String = ""
    @State private var searchText: String = ""
    @State private var displayLimit: Int = 60

    private var activeCategoryId: String {
        if !selectedCategoryId.isEmpty { return selectedCategoryId }
        return appState.vodCategories.first?.id ?? ""
    }

    private var currentItems: [VodItem] {
        appState.vodByCategory[activeCategoryId] ?? []
    }

    private var filteredItems: [VodItem] {
        guard !searchText.isEmpty else { return currentItems }
        return currentItems.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    private var visibleItems: ArraySlice<VodItem> {
        filteredItems.prefix(displayLimit)
    }

    private let columns = [
        GridItem(.adaptive(minimum: 120, maximum: 170), spacing: 14)
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(appState.vodCategories) { cat in
                        CategoryPill(title: cat.name, isSelected: activeCategoryId == cat.id, palette: palette) {
                            selectedCategoryId = cat.id
                            displayLimit = 60
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

            if let errorMsg = appState.categoryError(prefix: "vod", categoryId: activeCategoryId), currentItems.isEmpty {
                ServerErrorRetryView(message: errorMsg, palette: palette) {
                    Task {
                        if appState.vodCategories.isEmpty {
                            await appState.loadCategories()
                        } else {
                            await appState.retryCategory(prefix: "vod", categoryId: activeCategoryId)
                        }
                    }
                }
            } else if (appState.isCatalogLoading || appState.isLoadingCategory(prefix: "vod", categoryId: activeCategoryId)) && currentItems.isEmpty {
                ProgressView("جاري تحميل الأفلام...")
                    .tint(palette.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredItems.isEmpty && appState.continueWatching.isEmpty {
                EmptyStateBox(title: "لا يوجد محتوى في هذا القسم", palette: palette)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if !appState.continueWatching.isEmpty && searchText.isEmpty {
                            ContinueWatchingShelf(
                                entries: appState.continueWatching,
                                palette: palette,
                                onSelect: { entry in
                                    appState.resumeContinueWatching(entry)
                                }
                            )
                        }

                        if filteredItems.isEmpty {
                            EmptyStateBox(title: "لا يوجد محتوى في هذا القسم", palette: palette)
                                .padding(.top, 40)
                        } else {
                            LazyVGrid(columns: columns, spacing: 16) {
                                ForEach(visibleItems) { item in
                                    Button {
                                        appState.playVod(streamId: item.id, title: item.name, ext: item.ext, posterURL: item.posterURL)
                                    } label: {
                                        PosterCardView(
                                            title: item.name,
                                            posterURL: item.posterURL,
                                            badge: item.rating,
                                            isFavorite: appState.isFavorite(id: "vod_\(item.id)"),
                                            palette: palette,
                                            onToggleFavorite: {
                                                appState.toggleVodFavorite(item)
                                            }
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .onAppear {
                                        if item.id == visibleItems.last?.id, displayLimit < filteredItems.count {
                                            displayLimit += 60
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal, 16)
                        }
                    }
                    .padding(.vertical, 12)
                }
            }
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("الأفلام")
        .searchable(text: $searchText, prompt: "ابحث داخل هذا القسم...")
        .task(id: activeCategoryId) {
            guard !activeCategoryId.isEmpty else { return }
            displayLimit = 60
            await appState.ensureVodLoaded(categoryId: activeCategoryId)
        }
    }
}

private struct ContinueWatchingShelf: View {
    let entries: [ContinueWatchingEntry]
    let palette: OnyxPalette
    let onSelect: (ContinueWatchingEntry) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("متابعة المشاهدة")
                .font(.headline)
                .foregroundColor(palette.primary)
                .padding(.horizontal, 16)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(entries) { entry in
                        Button {
                            onSelect(entry)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ZStack(alignment: .bottom) {
                                    AsyncImage(url: URL(string: entry.posterURL ?? "")) { phase in
                                        if case .success(let img) = phase {
                                            img.resizable().scaledToFill()
                                        } else {
                                            ZStack {
                                                palette.surfaceElevated
                                                Image(systemName: "play.circle.fill")
                                                    .font(.title2)
                                                    .foregroundColor(palette.primary)
                                            }
                                        }
                                    }
                                    .frame(width: 150, height: 92)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))

                                    let progress = entry.durationSeconds > 0
                                        ? min(1, max(0.05, entry.positionSeconds / entry.durationSeconds))
                                        : 0.2
                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Rectangle().fill(.black.opacity(0.6))
                                            Rectangle()
                                                .fill(palette.primary)
                                                .frame(width: geo.size.width * progress)
                                        }
                                    }
                                    .frame(height: 4)
                                }
                                .frame(width: 150, height: 92)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.border, lineWidth: 1))

                                Text(entry.title)
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(palette.ivory)
                                    .lineLimit(1)
                                    .frame(width: 150, alignment: .leading)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

struct PosterCardView: View {
    let title: String
    let posterURL: String?
    let badge: String?
    let isFavorite: Bool
    let palette: OnyxPalette
    let onToggleFavorite: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                AsyncImage(url: URL(string: posterURL ?? "")) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        ZStack {
                            palette.surfaceElevated
                            Image(systemName: "film")
                                .font(.title2)
                                .foregroundColor(palette.muted)
                        }
                    }
                }
                .frame(height: 190)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.border, lineWidth: 1))

                if let onToggleFavorite {
                    Button(action: onToggleFavorite) {
                        Image(systemName: isFavorite ? "heart.fill" : "heart")
                            .font(.caption.bold())
                            .padding(6)
                            .background(.black.opacity(0.6))
                            .foregroundColor(isFavorite ? palette.primary : .white)
                            .clipShape(Circle())
                    }
                    .padding(6)
                }
            }

            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundColor(palette.ivory)
                .lineLimit(2)

            if let badge, !badge.isEmpty, badge != "0" {
                Text("★ \(badge)")
                    .font(.caption2)
                    .foregroundColor(palette.primary)
            }
        }
    }
}
