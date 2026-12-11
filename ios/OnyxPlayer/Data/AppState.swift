import Combine
import Foundation

@MainActor
final class AppState: ObservableObject {
    let configStore = RemoteConfigStore()
    let telemetry = TelemetryClient()
    private let xtreamClient = XtreamClient()
    private var cancellables = Set<AnyCancellable>()

    @Published var serverConnection: ServerConnection? {
        didSet { persistServerConnection() }
    }
    @Published var liveCategories: [MediaCategory] = []
    @Published var vodCategories: [MediaCategory] = []
    @Published var seriesCategories: [MediaCategory] = []

    // Per-category caches
    @Published var liveByCategory: [String: [LiveChannel]] = [:]
    @Published var vodByCategory: [String: [VodItem]] = [:]
    @Published var seriesByCategory: [String: [SeriesItem]] = [:]
    @Published var loadingCategoryKeys: Set<String> = []
    @Published var categoryErrors: [String: String] = [:]

    // Search
    @Published var allLiveForSearch: [LiveChannel]?
    @Published var allVodForSearch: [VodItem]?
    @Published var allSeriesForSearch: [SeriesItem]?
    @Published var isSearchIndexLoading: Bool = false
    @Published var searchIndexError: String?

    // EPG cache per stream_id
    @Published var epgByStreamId: [Int: [EpgListing]] = [:]

    // Favorites & continue watching
    @Published var favorites: [FavoriteEntry] = [] {
        didSet { persistFavorites() }
    }
    @Published var continueWatching: [ContinueWatchingEntry] = [] {
        didSet { persistContinueWatching() }
    }

    @Published var activePlayback: PlaybackRequest?
    @Published var activeSeriesForSheet: SeriesItem?
    @Published var isCatalogLoading: Bool = false
    @Published var catalogError: String?
    @Published var accountExpiredMessage: String?

    private let connectionKey = "onyx_ios_saved_server_connection_v3"
    private let legacySourceKey = "onyx_ios_saved_source_mode_v2"
    private let favoritesKey = "onyx_ios_saved_favorites_v3"
    private let continueWatchingKey = "onyx_ios_continue_watching_v1"
    private var lastSessionCheckDate: Date?

    init() {
        configStore.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        UserDefaults.standard.removeObject(forKey: legacySourceKey)
        restoreSavedState()
        if let conn = serverConnection {
            restoreCategoriesFromDisk(tenantCode: conn.tenantCode)
            Task {
                await configStore.refreshCurrentTenant()
                await recheckSessionIfNeeded(force: true)
                if accountExpiredMessage == nil {
                    await loadCategories()
                }
            }
        }
    }

    var isAuthenticated: Bool {
        serverConnection != nil && KeychainStore.loadCredentials() != nil
    }

    var orderedCandidateHosts: [String] {
        let configured = (configStore.config?.enabledOrderedHosts ?? [])
            .map { XtreamClient.normalizeHost($0.url) }
            .filter { !$0.isEmpty }
        var ordered: [String] = []
        if let savedHost = serverConnection?.activeHost {
            let normSaved = XtreamClient.normalizeHost(savedHost)
            if configured.isEmpty || configured.contains(normSaved) {
                ordered.append(normSaved)
            }
        }
        for host in configured where !ordered.contains(host) {
            ordered.append(host)
        }
        return ordered
    }

    var activeHostIdForTelemetry: String {
        guard let activeHost = serverConnection?.activeHost else { return "" }
        let normActive = XtreamClient.normalizeHost(activeHost)
        if let match = configStore.config?.hosts.first(where: { XtreamClient.normalizeHost($0.url) == normActive }) {
            return match.id
        }
        return ""
    }

    var currentSourceDisplayLabel: String {
        let code = serverConnection?.tenantCode ?? configStore.activeTenantCode
        guard let code else { return "غير متصل" }
        let brandName = configStore.config?.tenant?.displayName
        let base = (brandName?.isEmpty == false && brandName != code)
            ? "\(brandName!) (\(code))"
            : code
        if let user = KeychainStore.loadCredentials()?.username, !user.isEmpty {
            return "\(base) · \(user)"
        }
        return base
    }

    private func restoreSavedState() {
        if let data = UserDefaults.standard.data(forKey: connectionKey),
           let saved = try? JSONDecoder().decode(ServerConnection.self, from: data),
           KeychainStore.loadCredentials() != nil {
            serverConnection = saved
        } else {
            UserDefaults.standard.removeObject(forKey: connectionKey)
        }

        if let favData = UserDefaults.standard.data(forKey: favoritesKey),
           let savedFavs = try? JSONDecoder().decode([FavoriteEntry].self, from: favData) {
            favorites = savedFavs
        }

        if let cwData = UserDefaults.standard.data(forKey: continueWatchingKey),
           let savedCw = try? JSONDecoder().decode([ContinueWatchingEntry].self, from: cwData) {
            continueWatching = savedCw
        }
    }

    private func persistServerConnection() {
        if let serverConnection, let data = try? JSONEncoder().encode(serverConnection) {
            UserDefaults.standard.set(data, forKey: connectionKey)
        } else {
            UserDefaults.standard.removeObject(forKey: connectionKey)
        }
    }

    private func persistFavorites() {
        if let data = try? JSONEncoder().encode(favorites) {
            UserDefaults.standard.set(data, forKey: favoritesKey)
        }
    }

    private func persistContinueWatching() {
        if let data = try? JSONEncoder().encode(continueWatching) {
            UserDefaults.standard.set(data, forKey: continueWatchingKey)
        }
    }

    private func categoryCacheFileURL(tenantCode: String) -> URL? {
        let clean = tenantCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !clean.isEmpty else { return nil }
        return FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("onyx_cats_\(clean).json")
    }

    private func restoreCategoriesFromDisk(tenantCode: String) {
        guard let fileURL = categoryCacheFileURL(tenantCode: tenantCode),
              let data = try? Data(contentsOf: fileURL),
              let snap = try? JSONDecoder().decode(CategoryCacheSnapshot.self, from: data),
              snap.tenantCode.caseInsensitiveCompare(tenantCode) == .orderedSame
        else { return }
        liveCategories = snap.liveCategories
        vodCategories = snap.vodCategories
        seriesCategories = snap.seriesCategories
    }

    private func saveCategoriesToDisk(tenantCode: String) {
        guard let fileURL = categoryCacheFileURL(tenantCode: tenantCode) else { return }
        let snap = CategoryCacheSnapshot(
            tenantCode: tenantCode,
            liveCategories: liveCategories,
            vodCategories: vodCategories,
            seriesCategories: seriesCategories
        )
        if let data = try? JSONEncoder().encode(snap) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    private func promoteWorkingHost(_ host: String?) {
        guard let host, let conn = serverConnection else { return }
        let norm = XtreamClient.normalizeHost(host)
        if !norm.isEmpty && norm != XtreamClient.normalizeHost(conn.activeHost) {
            serverConnection = ServerConnection(tenantCode: conn.tenantCode, activeHost: norm)
        }
    }

    func connectServerCodeAccount(tenantCode: String, username: String, password: String) async -> String? {
        let hosts = orderedCandidateHosts
        switch await xtreamClient.authenticate(hosts: hosts, username: username, password: password) {
        case .success(let activeHost):
            KeychainStore.saveCredentials(username: username, password: password)
            serverConnection = ServerConnection(tenantCode: tenantCode, activeHost: activeHost)
            accountExpiredMessage = nil
            lastSessionCheckDate = Date()
            restoreCategoriesFromDisk(tenantCode: tenantCode)
            await loadCategories()
            return nil
        case .failure(let err):
            return err.messageAr
        }
    }

    func recheckSessionIfNeeded(force: Bool = false) async {
        guard let conn = serverConnection, let creds = KeychainStore.loadCredentials() else { return }
        if !force, let last = lastSessionCheckDate, Date().timeIntervalSince(last) < 1800 {
            return
        }
        let hosts = orderedCandidateHosts
        guard !hosts.isEmpty else { return }

        let outcome = await xtreamClient.recheckAccount(hosts: hosts, username: creds.username, password: creds.password)
        switch outcome {
        case .active(let host):
            lastSessionCheckDate = Date()
            accountExpiredMessage = nil
            promoteWorkingHost(host)
        case .invalidCredentials:
            lastSessionCheckDate = Date()
            reloginKeepingServerCode(message: "تغيّرت بيانات الدخول أو انتهت الجلسة، سجّل الدخول من جديد")
        case .expiredOrDisabled(let msg):
            lastSessionCheckDate = Date()
            reloginKeepingServerCode(message: msg)
        case .networkFailure:
            break
        }
    }

    func reloginKeepingServerCode(message: String? = nil) {
        KeychainStore.clearCredentials()
        serverConnection = nil
        activePlayback = nil
        activeSeriesForSheet = nil
        clearCaches()
        accountExpiredMessage = message
    }

    func dismissExpiredGateToLogin() {
        accountExpiredMessage = nil
    }

    func loadCategories() async {
        guard let conn = serverConnection,
              let creds = KeychainStore.loadCredentials(),
              !orderedCandidateHosts.isEmpty else { return }
        let hosts = orderedCandidateHosts
        isCatalogLoading = true
        catalogError = nil
        defer { isCatalogLoading = false }

        async let lRes = xtreamClient.fetchCategories(hosts: hosts, username: creds.username, password: creds.password, action: "get_live_categories")
        async let vRes = xtreamClient.fetchCategories(hosts: hosts, username: creds.username, password: creds.password, action: "get_vod_categories")
        async let sRes = xtreamClient.fetchCategories(hosts: hosts, username: creds.username, password: creds.password, action: "get_series_categories")

        let l = await lRes
        let v = await vRes
        let s = await sRes

        if l.workingHost == nil && v.workingHost == nil && s.workingHost == nil {
            catalogError = "تعذر الاتصال بالسيرفر"
            return
        }

        liveCategories = l.categories
        vodCategories = v.categories
        seriesCategories = s.categories
        promoteWorkingHost(l.workingHost ?? v.workingHost ?? s.workingHost)
        saveCategoriesToDisk(tenantCode: conn.tenantCode)

        if let firstLive = liveCategories.first {
            await ensureLiveLoaded(categoryId: firstLive.id)
        }
    }

    func ensureLiveLoaded(categoryId: String) async {
        guard !categoryId.isEmpty, liveByCategory[categoryId] == nil else { return }
        guard let creds = KeychainStore.loadCredentials(), !orderedCandidateHosts.isEmpty else { return }
        let loadKey = "live:\(categoryId)"
        guard !loadingCategoryKeys.contains(loadKey) else { return }
        loadingCategoryKeys.insert(loadKey)
        categoryErrors.removeValue(forKey: loadKey)
        defer { loadingCategoryKeys.remove(loadKey) }

        let targetCat = categoryId == "all" ? nil : categoryId
        let res = await xtreamClient.fetchLiveChannels(
            hosts: orderedCandidateHosts,
            username: creds.username,
            password: creds.password,
            categoryId: targetCat
        )
        if res.workingHost == nil {
            categoryErrors[loadKey] = "تعذر الاتصال بالسيرفر"
            return
        }
        promoteWorkingHost(res.workingHost)
        liveByCategory[categoryId] = res.items
    }

    func ensureVodLoaded(categoryId: String) async {
        guard !categoryId.isEmpty, vodByCategory[categoryId] == nil else { return }
        guard let creds = KeychainStore.loadCredentials(), !orderedCandidateHosts.isEmpty else { return }
        let loadKey = "vod:\(categoryId)"
        guard !loadingCategoryKeys.contains(loadKey) else { return }
        loadingCategoryKeys.insert(loadKey)
        categoryErrors.removeValue(forKey: loadKey)
        defer { loadingCategoryKeys.remove(loadKey) }

        let targetCat = categoryId == "all" ? nil : categoryId
        let res = await xtreamClient.fetchVodItems(
            hosts: orderedCandidateHosts,
            username: creds.username,
            password: creds.password,
            categoryId: targetCat
        )
        if res.workingHost == nil {
            categoryErrors[loadKey] = "تعذر الاتصال بالسيرفر"
            return
        }
        promoteWorkingHost(res.workingHost)
        vodByCategory[categoryId] = res.items
    }

    func ensureSeriesLoaded(categoryId: String) async {
        guard !categoryId.isEmpty, seriesByCategory[categoryId] == nil else { return }
        guard let creds = KeychainStore.loadCredentials(), !orderedCandidateHosts.isEmpty else { return }
        let loadKey = "series:\(categoryId)"
        guard !loadingCategoryKeys.contains(loadKey) else { return }
        loadingCategoryKeys.insert(loadKey)
        categoryErrors.removeValue(forKey: loadKey)
        defer { loadingCategoryKeys.remove(loadKey) }

        let targetCat = categoryId == "all" ? nil : categoryId
        let res = await xtreamClient.fetchSeriesItems(
            hosts: orderedCandidateHosts,
            username: creds.username,
            password: creds.password,
            categoryId: targetCat
        )
        if res.workingHost == nil {
            categoryErrors[loadKey] = "تعذر الاتصال بالسيرفر"
            return
        }
        promoteWorkingHost(res.workingHost)
        seriesByCategory[categoryId] = res.items
    }

    func retryCategory(prefix: String, categoryId: String) async {
        let loadKey = "\(prefix):\(categoryId)"
        categoryErrors.removeValue(forKey: loadKey)
        switch prefix {
        case "live":
            liveByCategory.removeValue(forKey: categoryId)
            await ensureLiveLoaded(categoryId: categoryId)
        case "vod":
            vodByCategory.removeValue(forKey: categoryId)
            await ensureVodLoaded(categoryId: categoryId)
        case "series":
            seriesByCategory.removeValue(forKey: categoryId)
            await ensureSeriesLoaded(categoryId: categoryId)
        default:
            break
        }
    }

    func isLoadingCategory(prefix: String, categoryId: String) -> Bool {
        loadingCategoryKeys.contains("\(prefix):\(categoryId)")
    }

    func categoryError(prefix: String, categoryId: String) -> String? {
        categoryErrors["\(prefix):\(categoryId)"] ?? catalogError
    }

    var liveSearchPool: [LiveChannel] {
        if let allLiveForSearch { return allLiveForSearch }
        var seen = Set<Int>()
        var result: [LiveChannel] = []
        for list in liveByCategory.values {
            for item in list where seen.insert(item.streamId).inserted {
                result.append(item)
            }
        }
        return result
    }

    var vodSearchPool: [VodItem] {
        if let allVodForSearch { return allVodForSearch }
        var seen = Set<Int>()
        var result: [VodItem] = []
        for list in vodByCategory.values {
            for item in list where seen.insert(item.id).inserted {
                result.append(item)
            }
        }
        return result
    }

    var seriesSearchPool: [SeriesItem] {
        if let allSeriesForSearch { return allSeriesForSearch }
        var seen = Set<Int>()
        var result: [SeriesItem] = []
        for list in seriesByCategory.values {
            for item in list where seen.insert(item.id).inserted {
                result.append(item)
            }
        }
        return result
    }

    func ensureSearchIndexLoaded(force: Bool = false) async {
        if !force && allLiveForSearch != nil && allVodForSearch != nil && allSeriesForSearch != nil {
            return
        }
        guard let creds = KeychainStore.loadCredentials(), !orderedCandidateHosts.isEmpty else { return }
        let hosts = orderedCandidateHosts
        isSearchIndexLoading = true
        searchIndexError = nil
        defer { isSearchIndexLoading = false }

        async let lRes = xtreamClient.fetchLiveChannels(hosts: hosts, username: creds.username, password: creds.password, categoryId: nil, timeoutInterval: 60)
        async let vRes = xtreamClient.fetchVodItems(hosts: hosts, username: creds.username, password: creds.password, categoryId: nil, timeoutInterval: 60)
        async let sRes = xtreamClient.fetchSeriesItems(hosts: hosts, username: creds.username, password: creds.password, categoryId: nil, timeoutInterval: 60)

        let l = await lRes
        let v = await vRes
        let s = await sRes

        if l.workingHost != nil { allLiveForSearch = l.items }
        if v.workingHost != nil { allVodForSearch = v.items }
        if s.workingHost != nil { allSeriesForSearch = s.items }

        if l.workingHost == nil && v.workingHost == nil && s.workingHost == nil {
            if liveSearchPool.isEmpty && vodSearchPool.isEmpty && seriesSearchPool.isEmpty {
                searchIndexError = "تعذر الاتصال بالسيرفر"
            }
            return
        }
        promoteWorkingHost(l.workingHost ?? v.workingHost ?? s.workingHost)
    }

    func loadEpg(for streamId: Int) async -> [EpgListing] {
        if let cached = epgByStreamId[streamId] {
            return cached
        }
        guard let creds = KeychainStore.loadCredentials(), !orderedCandidateHosts.isEmpty else { return [] }
        let items = await xtreamClient.fetchShortEpg(
            hosts: orderedCandidateHosts,
            username: creds.username,
            password: creds.password,
            streamId: streamId
        )
        epgByStreamId[streamId] = items
        return items
    }

    func fetchSeriesDetail(_ item: SeriesItem) async -> SeriesDetail? {
        guard let creds = KeychainStore.loadCredentials(), !orderedCandidateHosts.isEmpty else { return nil }
        let res = await xtreamClient.fetchSeriesDetail(
            hosts: orderedCandidateHosts,
            username: creds.username,
            password: creds.password,
            series: item
        )
        promoteWorkingHost(res.workingHost)
        return res.detail
    }

    func playLive(streamId: Int, title: String) {
        guard let creds = KeychainStore.loadCredentials() else { return }
        var urls: [URL] = []
        for host in orderedCandidateHosts {
            if let hls = XtreamClient.liveHlsURL(host: host, username: creds.username, password: creds.password, streamId: streamId) {
                urls.append(hls)
            }
            if let ts = XtreamClient.liveTsURL(host: host, username: creds.username, password: creds.password, streamId: streamId) {
                urls.append(ts)
            }
        }
        guard !urls.isEmpty else { return }
        activePlayback = PlaybackRequest(title: title, candidateURLs: urls, kind: .live, startPositionSeconds: 0, resumeSeed: nil)
    }

    func playVod(streamId: Int, title: String, ext: String, posterURL: String? = nil, startPositionSeconds: Double? = nil) {
        guard let creds = KeychainStore.loadCredentials() else { return }
        let urls = orderedCandidateHosts.compactMap {
            XtreamClient.vodURL(host: $0, username: creds.username, password: creds.password, streamId: streamId, ext: ext)
        }
        guard !urls.isEmpty else { return }
        let entryId = "vod_\(streamId)"
        let resumePos = startPositionSeconds ?? (continueWatching.first(where: { $0.id == entryId })?.positionSeconds ?? 0)
        let seed = ContinueWatchingSeed(
            id: entryId,
            title: title,
            kind: .vod,
            posterURL: posterURL,
            vodStreamId: streamId,
            vodExt: ext,
            episodeId: nil,
            episodeExt: nil,
            seriesItem: nil
        )
        activePlayback = PlaybackRequest(
            title: title,
            candidateURLs: urls,
            kind: .vod,
            startPositionSeconds: resumePos,
            resumeSeed: seed
        )
    }

    func playEpisode(_ episode: EpisodeItem, series: SeriesItem, startPositionSeconds: Double? = nil) {
        guard let creds = KeychainStore.loadCredentials() else { return }
        let urls = orderedCandidateHosts.compactMap {
            XtreamClient.episodeURL(host: $0, username: creds.username, password: creds.password, episodeId: episode.id, ext: episode.ext)
        }
        guard !urls.isEmpty else { return }
        let entryId = "ep_\(episode.id)"
        let fullTitle = "\(series.name) · \(episode.title)"
        let resumePos = startPositionSeconds ?? (continueWatching.first(where: { $0.id == entryId })?.positionSeconds ?? 0)
        let seed = ContinueWatchingSeed(
            id: entryId,
            title: fullTitle,
            kind: .series,
            posterURL: series.posterURL,
            vodStreamId: nil,
            vodExt: nil,
            episodeId: episode.id,
            episodeExt: episode.ext,
            seriesItem: series
        )
        activePlayback = PlaybackRequest(
            title: fullTitle,
            candidateURLs: urls,
            kind: .series,
            startPositionSeconds: resumePos,
            resumeSeed: seed
        )
    }

    func recordPlaybackProgress(seed: ContinueWatchingSeed?, positionSeconds: Double, durationSeconds: Double) {
        guard let seed, seed.kind != .live, durationSeconds > 30 else { return }
        let fraction = positionSeconds / durationSeconds
        if fraction >= 0.95 {
            continueWatching.removeAll { $0.id == seed.id }
            return
        }
        guard positionSeconds >= 15 else { return }
        let entry = ContinueWatchingEntry(
            id: seed.id,
            title: seed.title,
            kind: seed.kind,
            posterURL: seed.posterURL,
            vodStreamId: seed.vodStreamId,
            vodExt: seed.vodExt,
            episodeId: seed.episodeId,
            episodeExt: seed.episodeExt,
            seriesItem: seed.seriesItem,
            positionSeconds: positionSeconds,
            durationSeconds: durationSeconds,
            updatedAt: Date().timeIntervalSince1970
        )
        continueWatching.removeAll { $0.id == seed.id }
        continueWatching.insert(entry, at: 0)
        if continueWatching.count > 30 {
            continueWatching = Array(continueWatching.prefix(30))
        }
    }

    func resumeContinueWatching(_ entry: ContinueWatchingEntry) {
        switch entry.kind {
        case .vod:
            if let vodId = entry.vodStreamId {
                playVod(
                    streamId: vodId,
                    title: entry.title,
                    ext: entry.vodExt ?? "mp4",
                    posterURL: entry.posterURL,
                    startPositionSeconds: entry.positionSeconds
                )
            }
        case .series:
            if let epId = entry.episodeId, let series = entry.seriesItem {
                let titleOnly = entry.title.components(separatedBy: " · ").last ?? entry.title
                let ep = EpisodeItem(id: epId, episodeNum: 1, title: titleOnly, ext: entry.episodeExt ?? "mp4", duration: nil)
                playEpisode(ep, series: series, startPositionSeconds: entry.positionSeconds)
            }
        case .live:
            break
        }
    }

    func isFavorite(id: String) -> Bool {
        favorites.contains { $0.id == id }
    }

    func toggleLiveFavorite(_ channel: LiveChannel) {
        if let idx = favorites.firstIndex(where: { $0.id == channel.id }) {
            favorites.remove(at: idx)
        } else {
            favorites.insert(
                FavoriteEntry(
                    id: channel.id,
                    title: channel.name,
                    kind: .live,
                    posterURL: channel.iconURL,
                    liveStreamId: channel.streamId,
                    vodStreamId: nil,
                    vodExt: nil,
                    seriesItem: nil
                ),
                at: 0
            )
        }
    }

    func toggleVodFavorite(_ item: VodItem) {
        let favId = "vod_\(item.id)"
        if let idx = favorites.firstIndex(where: { $0.id == favId }) {
            favorites.remove(at: idx)
        } else {
            favorites.insert(
                FavoriteEntry(
                    id: favId,
                    title: item.name,
                    kind: .vod,
                    posterURL: item.posterURL,
                    liveStreamId: nil,
                    vodStreamId: item.id,
                    vodExt: item.ext,
                    seriesItem: nil
                ),
                at: 0
            )
        }
    }

    func toggleSeriesFavorite(_ item: SeriesItem) {
        let favId = "series_\(item.id)"
        if let idx = favorites.firstIndex(where: { $0.id == favId }) {
            favorites.remove(at: idx)
        } else {
            favorites.insert(
                FavoriteEntry(
                    id: favId,
                    title: item.name,
                    kind: .series,
                    posterURL: item.posterURL,
                    liveStreamId: nil,
                    vodStreamId: nil,
                    vodExt: nil,
                    seriesItem: item
                ),
                at: 0
            )
        }
    }

    func openFavorite(_ fav: FavoriteEntry) {
        switch fav.kind {
        case .live:
            if let streamId = fav.liveStreamId {
                playLive(streamId: streamId, title: fav.title)
            }
        case .vod:
            if let streamId = fav.vodStreamId {
                playVod(streamId: streamId, title: fav.title, ext: fav.vodExt ?? "mp4", posterURL: fav.posterURL)
            }
        case .series:
            if let series = fav.seriesItem {
                activeSeriesForSheet = series
            }
        }
    }

    func disconnectSource() {
        serverConnection = nil
        KeychainStore.clearCredentials()
        configStore.clearTenant()
        accountExpiredMessage = nil
        clearCaches()
        liveCategories = []
        vodCategories = []
        seriesCategories = []
        activePlayback = nil
        activeSeriesForSheet = nil
    }

    private func clearCaches() {
        liveByCategory = [:]
        vodByCategory = [:]
        seriesByCategory = [:]
        loadingCategoryKeys = []
        categoryErrors = [:]
        allLiveForSearch = nil
        allVodForSearch = nil
        allSeriesForSearch = nil
        epgByStreamId = [:]
    }

    func startTelemetry() {
        telemetry.startForegroundHeartbeat { [weak self] in
            guard let self else { return ("ONYX", nil, "", "idle") }
            let code = self.serverConnection?.tenantCode ?? (self.configStore.activeTenantCode ?? "ONYX")
            let user = KeychainStore.loadCredentials()?.username
            let state = self.activePlayback?.kind.rawValue ?? "idle"
            let hostId = self.activeHostIdForTelemetry
            return (code, user, hostId, state)
        }
    }
}
