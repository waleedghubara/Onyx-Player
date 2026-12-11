import SwiftUI

struct SeriesCatalogView: View {
    @ObservedObject var appState: AppState
    let palette: OnyxPalette

    @State private var selectedCategoryId: String = ""
    @State private var searchText: String = ""
    @State private var displayLimit: Int = 60

    private var activeCategoryId: String {
        if !selectedCategoryId.isEmpty { return selectedCategoryId }
        return appState.seriesCategories.first?.id ?? ""
    }

    private var currentItems: [SeriesItem] {
        appState.seriesByCategory[activeCategoryId] ?? []
    }

    private var filteredItems: [SeriesItem] {
        guard !searchText.isEmpty else { return currentItems }
        return currentItems.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    private var visibleItems: ArraySlice<SeriesItem> {
        filteredItems.prefix(displayLimit)
    }

    private let columns = [
        GridItem(.adaptive(minimum: 120, maximum: 170), spacing: 14)
    ]

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(appState.seriesCategories) { cat in
                        CategoryPill(title: cat.name, isSelected: activeCategoryId == cat.id, palette: palette) {
                            selectedCategoryId = cat.id
                            displayLimit = 60
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }

            if let errorMsg = appState.categoryError(prefix: "series", categoryId: activeCategoryId), currentItems.isEmpty {
                ServerErrorRetryView(message: errorMsg, palette: palette) {
                    Task {
                        if appState.seriesCategories.isEmpty {
                            await appState.loadCategories()
                        } else {
                            await appState.retryCategory(prefix: "series", categoryId: activeCategoryId)
                        }
                    }
                }
            } else if (appState.isCatalogLoading || appState.isLoadingCategory(prefix: "series", categoryId: activeCategoryId)) && currentItems.isEmpty {
                ProgressView("جاري تحميل المسلسلات...")
                    .tint(palette.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredItems.isEmpty {
                EmptyStateBox(title: "لا يوجد محتوى في هذا القسم", palette: palette)
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(visibleItems) { item in
                            Button {
                                appState.activeSeriesForSheet = item
                            } label: {
                                PosterCardView(
                                    title: item.name,
                                    posterURL: item.posterURL,
                                    badge: item.rating,
                                    isFavorite: appState.isFavorite(id: "series_\(item.id)"),
                                    palette: palette,
                                    onToggleFavorite: {
                                        appState.toggleSeriesFavorite(item)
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
                    .padding(16)
                }
            }
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("المسلسلات")
        .searchable(text: $searchText, prompt: "ابحث داخل هذا القسم...")
        .task(id: activeCategoryId) {
            guard !activeCategoryId.isEmpty else { return }
            displayLimit = 60
            await appState.ensureSeriesLoaded(categoryId: activeCategoryId)
        }
    }
}

struct SeriesDetailSheet: View {
    let series: SeriesItem
    @ObservedObject var appState: AppState
    let palette: OnyxPalette

    @Environment(\.dismiss) private var dismiss
    @State private var detail: SeriesDetail?
    @State private var selectedSeasonIndex = 0
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            Group {
                if isLoading {
                    ProgressView("جاري تحميل الحلقات...")
                        .tint(palette.primary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let detail, !detail.seasons.isEmpty {
                    List {
                        if let plot = detail.plot, !plot.isEmpty {
                            Section {
                                Text(plot)
                                    .font(.subheadline)
                                    .foregroundColor(palette.muted)
                            }
                            .listRowBackground(palette.surface)
                        }

                        if detail.seasons.count > 1 {
                            Section("الموسم") {
                                Picker("الموسم", selection: $selectedSeasonIndex) {
                                    ForEach(detail.seasons.indices, id: \.self) { idx in
                                        Text("الموسم \(detail.seasons[idx].seasonNumber)").tag(idx)
                                    }
                                }
                                .pickerStyle(.segmented)
                            }
                            .listRowBackground(palette.surface)
                        }

                        let season = detail.seasons[min(selectedSeasonIndex, detail.seasons.count - 1)]
                        Section("الحلقات (\(season.episodes.count))") {
                            ForEach(season.episodes) { ep in
                                Button {
                                    dismiss()
                                    appState.playEpisode(ep, series: series)
                                } label: {
                                    HStack {
                                        Text("الحلقة \(ep.episodeNum > 0 ? ep.episodeNum : 1)")
                                            .font(.caption.bold())
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(palette.primary)
                                            .foregroundColor(.black)
                                            .clipShape(Capsule())
                                        Text(ep.title)
                                            .font(.body)
                                            .foregroundColor(palette.ivory)
                                            .lineLimit(1)
                                        Spacer()
                                        Image(systemName: "play.circle.fill")
                                            .foregroundColor(palette.primary)
                                    }
                                }
                                .listRowBackground(palette.surface)
                            }
                        }
                    }
                    .scrollContentBackground(.hidden)
                } else {
                    EmptyStateBox(title: "لا يوجد محتوى في هذا القسم", palette: palette)
                }
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(series.name)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        appState.toggleSeriesFavorite(series)
                    } label: {
                        Image(systemName: appState.isFavorite(id: "series_\(series.id)") ? "heart.fill" : "heart")
                            .foregroundColor(palette.primary)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("إغلاق") { dismiss() }
                        .foregroundColor(palette.primary)
                }
            }
        }
        .task {
            isLoading = true
            detail = await appState.fetchSeriesDetail(series)
            isLoading = false
        }
    }
}
