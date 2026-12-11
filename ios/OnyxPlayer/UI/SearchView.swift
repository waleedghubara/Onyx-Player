import SwiftUI

struct SearchView: View {
    @ObservedObject var appState: AppState
    let palette: OnyxPalette

    @State private var query: String = ""

    private var cleanQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingLive: [LiveChannel] {
        guard cleanQuery.count >= 2 else { return [] }
        return Array(appState.liveSearchPool.filter { $0.name.localizedCaseInsensitiveContains(cleanQuery) }.prefix(100))
    }

    private var matchingVod: [VodItem] {
        guard cleanQuery.count >= 2 else { return [] }
        return Array(appState.vodSearchPool.filter { $0.name.localizedCaseInsensitiveContains(cleanQuery) }.prefix(100))
    }

    private var matchingSeries: [SeriesItem] {
        guard cleanQuery.count >= 2 else { return [] }
        return Array(appState.seriesSearchPool.filter { $0.name.localizedCaseInsensitiveContains(cleanQuery) }.prefix(100))
    }

    private var hasAnyLocalData: Bool {
        !appState.liveSearchPool.isEmpty || !appState.vodSearchPool.isEmpty || !appState.seriesSearchPool.isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            if appState.isSearchIndexLoading && hasAnyLocalData {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(palette.primary)
                        .scaleEffect(0.85)
                    Text("جاري تحميل بقية الفهرس بالخلفية...")
                        .font(.caption)
                        .foregroundColor(palette.muted)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(palette.surface)
            }

            Group {
                if let err = appState.searchIndexError, !hasAnyLocalData {
                    ServerErrorRetryView(message: err, palette: palette) {
                        Task { await appState.ensureSearchIndexLoaded(force: true) }
                    }
                } else if appState.isSearchIndexLoading && !hasAnyLocalData {
                    ProgressView("جاري تجهيز البحث الشامل...")
                        .tint(palette.primary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if cleanQuery.count < 2 {
                    EmptyStateBox(title: "اكتب كلمتين أو حرفين للبحث في كل الأقسام", palette: palette)
                } else if matchingLive.isEmpty && matchingVod.isEmpty && matchingSeries.isEmpty {
                    EmptyStateBox(title: "لا توجد نتائج مطابقة", palette: palette)
                } else {
                    List {
                        if !matchingLive.isEmpty {
                            Section("المباشر (\(matchingLive.count))") {
                                ForEach(matchingLive) { ch in
                                    Button {
                                        appState.playLive(streamId: ch.streamId, title: ch.name)
                                    } label: {
                                        HStack {
                                            Image(systemName: "tv")
                                                .foregroundColor(palette.primary)
                                            Text(ch.name)
                                                .foregroundColor(palette.ivory)
                                                .lineLimit(1)
                                            Spacer()
                                            Image(systemName: "play.fill")
                                                .foregroundColor(palette.primary)
                                        }
                                    }
                                    .listRowBackground(palette.surface)
                                }
                            }
                        }

                        if !matchingVod.isEmpty {
                            Section("الأفلام (\(matchingVod.count))") {
                                ForEach(matchingVod) { vod in
                                    Button {
                                        appState.playVod(streamId: vod.id, title: vod.name, ext: vod.ext, posterURL: vod.posterURL)
                                    } label: {
                                        HStack {
                                            Image(systemName: "film")
                                                .foregroundColor(palette.primary)
                                            Text(vod.name)
                                                .foregroundColor(palette.ivory)
                                                .lineLimit(1)
                                            Spacer()
                                            Image(systemName: "play.fill")
                                                .foregroundColor(palette.primary)
                                        }
                                    }
                                    .listRowBackground(palette.surface)
                                }
                            }
                        }

                        if !matchingSeries.isEmpty {
                            Section("المسلسلات (\(matchingSeries.count))") {
                                ForEach(matchingSeries) { series in
                                    Button {
                                        appState.activeSeriesForSheet = series
                                    } label: {
                                        HStack {
                                            Image(systemName: "play.rectangle.on.rectangle")
                                                .foregroundColor(palette.primary)
                                            Text(series.name)
                                                .foregroundColor(palette.ivory)
                                                .lineLimit(1)
                                            Spacer()
                                            Image(systemName: "list.bullet")
                                                .foregroundColor(palette.primary)
                                        }
                                    }
                                    .listRowBackground(palette.surface)
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("البحث")
        .searchable(text: $query, prompt: "ابحث في المباشر والأفلام والمسلسلات...")
        .task {
            await appState.ensureSearchIndexLoaded()
        }
    }
}
