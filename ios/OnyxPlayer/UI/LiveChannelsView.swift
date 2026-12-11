import SwiftUI

struct LiveChannelsView: View {
    @ObservedObject var appState: AppState
    let palette: OnyxPalette

    @State private var selectedCategoryId: String = ""
    @State private var searchText: String = ""
    @State private var selectedChannelForEpg: LiveChannel?
    @State private var epgListings: [EpgListing] = []

    private var activeCategoryId: String {
        if !selectedCategoryId.isEmpty { return selectedCategoryId }
        return appState.liveCategories.first?.id ?? ""
    }

    private var currentItems: [LiveChannel] {
        appState.liveByCategory[activeCategoryId] ?? []
    }

    private var filteredChannels: [LiveChannel] {
        guard !searchText.isEmpty else { return currentItems }
        return currentItems.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        VStack(spacing: 0) {
            categoryBar

            if let errorMsg = appState.categoryError(prefix: "live", categoryId: activeCategoryId), currentItems.isEmpty {
                ServerErrorRetryView(message: errorMsg, palette: palette) {
                    Task {
                        if appState.liveCategories.isEmpty {
                            await appState.loadCategories()
                        } else {
                            await appState.retryCategory(prefix: "live", categoryId: activeCategoryId)
                        }
                    }
                }
            } else if (appState.isCatalogLoading || appState.isLoadingCategory(prefix: "live", categoryId: activeCategoryId)) && currentItems.isEmpty {
                ProgressView("جاري تحميل القنوات...")
                    .tint(palette.primary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredChannels.isEmpty {
                EmptyStateBox(title: "لا يوجد محتوى في هذا القسم", palette: palette)
            } else {
                List(filteredChannels) { channel in
                    HStack(spacing: 12) {
                        Button {
                            selectedChannelForEpg = channel
                            appState.playLive(streamId: channel.streamId, title: channel.name)
                        } label: {
                            HStack(spacing: 12) {
                                AsyncImage(url: URL(string: channel.iconURL ?? "")) { phase in
                                    if case .success(let img) = phase {
                                        img.resizable().scaledToFit()
                                    } else {
                                        Image(systemName: "tv")
                                            .foregroundColor(palette.primary)
                                    }
                                }
                                .frame(width: 44, height: 44)
                                .background(palette.surfaceElevated)
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                                Text(channel.name)
                                    .font(.body.weight(.medium))
                                    .foregroundColor(palette.ivory)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            selectedChannelForEpg = channel
                        } label: {
                            Image(systemName: "clock.badge")
                                .foregroundColor(selectedChannelForEpg?.id == channel.id ? palette.primary : palette.muted)
                        }
                        .buttonStyle(.plain)

                        Button {
                            appState.toggleLiveFavorite(channel)
                        } label: {
                            Image(systemName: appState.isFavorite(id: channel.id) ? "heart.fill" : "heart")
                                .foregroundColor(appState.isFavorite(id: channel.id) ? palette.primary : palette.muted)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                    .listRowBackground(palette.surface)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }

            if let ch = selectedChannelForEpg, !epgListings.isEmpty {
                EpgBarView(channelName: ch.name, listings: epgListings, palette: palette)
            }
        }
        .background(palette.background.ignoresSafeArea())
        .navigationTitle("البث المباشر")
        .searchable(text: $searchText, prompt: "ابحث داخل هذا القسم...")
        .task(id: activeCategoryId) {
            guard !activeCategoryId.isEmpty else { return }
            await appState.ensureLiveLoaded(categoryId: activeCategoryId)
        }
        .task(id: selectedChannelForEpg?.streamId) {
            guard let streamId = selectedChannelForEpg?.streamId else {
                epgListings = []
                return
            }
            epgListings = await appState.loadEpg(for: streamId)
        }
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(appState.liveCategories) { cat in
                    CategoryPill(title: cat.name, isSelected: activeCategoryId == cat.id, palette: palette) {
                        selectedCategoryId = cat.id
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
    }
}

private struct EpgBarView: View {
    let channelName: String
    let listings: [EpgListing]
    let palette: OnyxPalette

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(channelName)
                .font(.caption.bold())
                .foregroundColor(palette.primary)
            if let nowItem = listings.first {
                HStack(spacing: 6) {
                    Text("الآن:")
                        .font(.caption2.bold())
                        .foregroundColor(palette.accent)
                    Text(nowItem.title)
                        .font(.caption)
                        .foregroundColor(palette.ivory)
                        .lineLimit(1)
                    Spacer()
                    if !nowItem.startText.isEmpty {
                        Text("\(nowItem.startText)-\(nowItem.endText)")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(palette.muted)
                    }
                }
            }
            if listings.count > 1 {
                let nextItem = listings[1]
                HStack(spacing: 6) {
                    Text("التالي:")
                        .font(.caption2.bold())
                        .foregroundColor(palette.muted)
                    Text(nextItem.title)
                        .font(.caption)
                        .foregroundColor(palette.muted)
                        .lineLimit(1)
                    Spacer()
                    if !nextItem.startText.isEmpty {
                        Text("\(nextItem.startText)-\(nextItem.endText)")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(palette.muted)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(palette.surface)
        .overlay(Rectangle().frame(height: 1).foregroundColor(palette.border), alignment: .top)
    }
}

struct CategoryPill: View {
    let title: String
    let isSelected: Bool
    let palette: OnyxPalette
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(isSelected ? palette.primary : palette.surface)
                .foregroundColor(isSelected ? .black : palette.ivory)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(isSelected ? palette.primary : palette.border, lineWidth: 1))
        }
    }
}

struct EmptyStateBox: View {
    let title: String
    let palette: OnyxPalette

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "film.stack")
                .font(.system(size: 38))
                .foregroundColor(palette.muted)
            Text(title)
                .font(.headline)
                .foregroundColor(palette.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ServerErrorRetryView: View {
    let message: String
    let palette: OnyxPalette
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 40))
                .foregroundColor(palette.danger)
            Text(message)
                .font(.headline)
                .foregroundColor(palette.ivory)
                .multilineTextAlignment(.center)
            Button(action: onRetry) {
                Text("إعادة المحاولة")
                    .font(.subheadline.bold())
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .background(palette.primary)
                    .foregroundColor(.black)
                    .clipShape(Capsule())
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
