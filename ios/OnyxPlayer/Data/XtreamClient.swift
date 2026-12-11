import Foundation

struct XtreamClientError: LocalizedError {
    let messageAr: String
    var errorDescription: String? { messageAr }
}

enum SessionCheckOutcome: Sendable {
    case active(host: String)
    case invalidCredentials
    case expiredOrDisabled(messageAr: String)
    case networkFailure
}

private struct FlexString: Decodable {
    let value: String

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let s = try? container.decode(String.self) {
            value = s.trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let i = try? container.decode(Int.self) {
            value = String(i)
        } else if let d = try? container.decode(Double.self) {
            value = d.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(d)) : String(d)
        } else {
            value = ""
        }
    }
}

private struct FlexInt: Decodable {
    let value: Int

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let i = try? container.decode(Int.self) {
            value = i
        } else if let d = try? container.decode(Double.self) {
            value = Int(d)
        } else if let s = try? container.decode(String.self),
                  let parsed = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
            value = parsed
        } else {
            value = 0
        }
    }
}

private struct XtreamAuthResponseDTO: Decodable {
    let userInfo: UserInfoDTO?

    enum CodingKeys: String, CodingKey {
        case userInfo = "user_info"
    }

    struct UserInfoDTO: Decodable {
        let auth: FlexInt?
        let status: FlexString?
        let expDate: FlexString?

        enum CodingKeys: String, CodingKey {
            case auth, status
            case expDate = "exp_date"
        }
    }
}

private struct XtreamCategoryDTO: Decodable {
    let categoryId: FlexString?
    let categoryName: FlexString?

    enum CodingKeys: String, CodingKey {
        case categoryId = "category_id"
        case categoryName = "category_name"
    }
}

private struct XtreamLiveDTO: Decodable {
    let streamId: FlexInt?
    let name: FlexString?
    let categoryId: FlexString?
    let streamIcon: FlexString?

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case name
        case categoryId = "category_id"
        case streamIcon = "stream_icon"
    }
}

private struct XtreamVodDTO: Decodable {
    let streamId: FlexInt?
    let name: FlexString?
    let categoryId: FlexString?
    let streamIcon: FlexString?
    let containerExtension: FlexString?
    let rating: FlexString?

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case name
        case categoryId = "category_id"
        case streamIcon = "stream_icon"
        case containerExtension = "container_extension"
        case rating
    }
}

private struct XtreamSeriesDTO: Decodable {
    let seriesId: FlexInt?
    let name: FlexString?
    let categoryId: FlexString?
    let cover: FlexString?
    let plot: FlexString?
    let rating: FlexString?

    enum CodingKeys: String, CodingKey {
        case seriesId = "series_id"
        case name
        case categoryId = "category_id"
        case cover, plot, rating
    }
}

private struct XtreamSeriesInfoDTO: Decodable {
    let info: InfoDTO?
    let episodes: [String: [EpisodeDTO]]?

    struct InfoDTO: Decodable {
        let name: FlexString?
        let plot: FlexString?
        let cover: FlexString?
    }

    struct EpisodeDTO: Decodable {
        let id: FlexString?
        let episodeNum: FlexInt?
        let title: FlexString?
        let containerExtension: FlexString?
        let info: EpInfoDTO?

        enum CodingKeys: String, CodingKey {
            case id, title, info
            case episodeNum = "episode_num"
            case containerExtension = "container_extension"
        }

        struct EpInfoDTO: Decodable {
            let duration: FlexString?
        }
    }
}

private struct XtreamShortEpgDTO: Decodable {
    let epgListings: [EpgEntryDTO]?

    enum CodingKeys: String, CodingKey {
        case epgListings = "epg_listings"
    }

    struct EpgEntryDTO: Decodable {
        let id: FlexString?
        let title: FlexString?
        let start: FlexString?
        let end: FlexString?
        let startTimestamp: FlexString?
        let stopTimestamp: FlexString?

        enum CodingKeys: String, CodingKey {
            case id, title, start, end
            case startTimestamp = "start_timestamp"
            case stopTimestamp = "stop_timestamp"
        }
    }
}

final class XtreamClient: Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    private static let strictPathSegmentChars = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )

    static func encodeSegment(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: strictPathSegmentChars) ?? s
    }

    static func normalizeHost(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return "" }
        if !s.lowercased().hasPrefix("http://") && !s.lowercased().hasPrefix("https://") {
            s = "http://\(s)"
        }
        if let range = s.range(of: "/player_api.php", options: .caseInsensitive) {
            s = String(s[..<range.lowerBound])
        }
        if let range = s.range(of: "/get.php", options: .caseInsensitive) {
            s = String(s[..<range.lowerBound])
        }
        while s.hasSuffix("/") {
            s.removeLast()
        }
        return s
    }

    private func apiURL(
        host: String,
        username: String,
        password: String,
        action: String? = nil,
        categoryId: String? = nil,
        extra: [String: String] = [:]
    ) -> URL? {
        let base = Self.normalizeHost(host)
        guard var comps = URLComponents(string: "\(base)/player_api.php") else { return nil }
        var items = [
            URLQueryItem(name: "username", value: username),
            URLQueryItem(name: "password", value: password),
        ]
        if let action {
            items.append(URLQueryItem(name: "action", value: action))
        }
        if let categoryId, !categoryId.isEmpty, categoryId != "all" {
            items.append(URLQueryItem(name: "category_id", value: categoryId))
        }
        for (k, v) in extra {
            items.append(URLQueryItem(name: k, value: v))
        }
        comps.queryItems = items
        return comps.url
    }

    func recheckAccount(hosts: [String], username: String, password: String) async -> SessionCheckOutcome {
        let cleanHosts = hosts.map(Self.normalizeHost).filter { !$0.isEmpty }
        guard !cleanHosts.isEmpty else { return .networkFailure }

        var sawAuthFail = false
        var sawDisabled = false

        for host in cleanHosts {
            guard let url = apiURL(host: host, username: username, password: password) else { continue }
            var req = URLRequest(url: url)
            req.timeoutInterval = 10
            guard let (data, resp) = try? await session.data(for: req),
                  let http = resp as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let decoded = try? JSONDecoder().decode(XtreamAuthResponseDTO.self, from: data),
                  let userInfo = decoded.userInfo
            else {
                continue
            }

            let authInt = userInfo.auth?.value ?? 0
            if authInt == 1 {
                let status = userInfo.status?.value ?? ""
                let lower = status.lowercased()
                if ["disabled", "banned", "suspended", "blocked"].contains(lower) {
                    sawDisabled = true
                    continue
                }
                if lower == "expired" {
                    return .expiredOrDisabled(messageAr: "انتهت صلاحية هذا الحساب أو تم إيقافه")
                }
                if let expStr = userInfo.expDate?.value,
                   let expSec = TimeInterval(expStr),
                   expSec > 0 && expSec <= Date().timeIntervalSince1970 {
                    return .expiredOrDisabled(messageAr: "انتهت صلاحية هذا الحساب")
                }
                return .active(host: host)
            } else {
                sawAuthFail = true
            }
        }

        if sawDisabled {
            return .expiredOrDisabled(messageAr: "هذا الحساب موقوف حالياً")
        }
        if sawAuthFail {
            return .invalidCredentials
        }
        return .networkFailure
    }

    func authenticate(hosts: [String], username: String, password: String) async -> Result<String, XtreamClientError> {
        switch await recheckAccount(hosts: hosts, username: username, password: password) {
        case .active(let host):
            return .success(host)
        case .invalidCredentials:
            return .failure(XtreamClientError(messageAr: "اسم المستخدم أو كلمة المرور غير صحيحة"))
        case .expiredOrDisabled(let msg):
            return .failure(XtreamClientError(messageAr: msg))
        case .networkFailure:
            return .failure(XtreamClientError(messageAr: "تعذر الاتصال بالسيرفر"))
        }
    }

    func fetchCategories(
        hosts: [String],
        username: String,
        password: String,
        action: String
    ) async -> (categories: [MediaCategory], workingHost: String?) {
        guard let (dtos, host): ([XtreamCategoryDTO], String) = await fetchWithHostFailover(
            hosts: hosts,
            username: username,
            password: password,
            action: action
        ) else {
            return ([], nil)
        }
        let items = dtos.compactMap { dto -> MediaCategory? in
            let id = dto.categoryId?.value ?? ""
            let name = dto.categoryName?.value ?? ""
            guard !id.isEmpty, !name.isEmpty else { return nil }
            return MediaCategory(id: id, name: name)
        }
        return (items, host)
    }

    func fetchLiveChannels(
        hosts: [String],
        username: String,
        password: String,
        categoryId: String? = nil,
        timeoutInterval: TimeInterval = 25
    ) async -> (items: [LiveChannel], workingHost: String?) {
        guard let (dtos, host): ([XtreamLiveDTO], String) = await fetchWithHostFailover(
            hosts: hosts,
            username: username,
            password: password,
            action: "get_live_streams",
            categoryId: categoryId,
            timeoutInterval: timeoutInterval
        ) else {
            return ([], nil)
        }
        let items = dtos.compactMap { dto -> LiveChannel? in
            let streamId = dto.streamId?.value ?? 0
            let name = dto.name?.value ?? ""
            guard streamId > 0, !name.isEmpty else { return nil }
            return LiveChannel(
                id: "live_\(streamId)",
                streamId: streamId,
                name: name,
                categoryId: dto.categoryId?.value ?? "",
                iconURL: dto.streamIcon?.value.nonEmptyOrNil
            )
        }
        return (items, host)
    }

    func fetchVodItems(
        hosts: [String],
        username: String,
        password: String,
        categoryId: String? = nil,
        timeoutInterval: TimeInterval = 25
    ) async -> (items: [VodItem], workingHost: String?) {
        guard let (dtos, host): ([XtreamVodDTO], String) = await fetchWithHostFailover(
            hosts: hosts,
            username: username,
            password: password,
            action: "get_vod_streams",
            categoryId: categoryId,
            timeoutInterval: timeoutInterval
        ) else {
            return ([], nil)
        }
        let items = dtos.compactMap { dto -> VodItem? in
            let id = dto.streamId?.value ?? 0
            let name = dto.name?.value ?? ""
            guard id > 0, !name.isEmpty else { return nil }
            let ext = (dto.containerExtension?.value ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "."))
            return VodItem(
                id: id,
                name: name,
                categoryId: dto.categoryId?.value ?? "",
                posterURL: dto.streamIcon?.value.nonEmptyOrNil,
                ext: ext.isEmpty ? "mp4" : ext,
                rating: dto.rating?.value.nonEmptyOrNil
            )
        }
        return (items, host)
    }

    func fetchSeriesItems(
        hosts: [String],
        username: String,
        password: String,
        categoryId: String? = nil,
        timeoutInterval: TimeInterval = 25
    ) async -> (items: [SeriesItem], workingHost: String?) {
        guard let (dtos, host): ([XtreamSeriesDTO], String) = await fetchWithHostFailover(
            hosts: hosts,
            username: username,
            password: password,
            action: "get_series",
            categoryId: categoryId,
            timeoutInterval: timeoutInterval
        ) else {
            return ([], nil)
        }
        let items = dtos.compactMap { dto -> SeriesItem? in
            let id = dto.seriesId?.value ?? 0
            let name = dto.name?.value ?? ""
            guard id > 0, !name.isEmpty else { return nil }
            return SeriesItem(
                id: id,
                name: name,
                categoryId: dto.categoryId?.value ?? "",
                posterURL: dto.cover?.value.nonEmptyOrNil,
                plot: dto.plot?.value.nonEmptyOrNil,
                rating: dto.rating?.value.nonEmptyOrNil
            )
        }
        return (items, host)
    }

    func fetchSeriesDetail(
        hosts: [String],
        username: String,
        password: String,
        series: SeriesItem
    ) async -> (detail: SeriesDetail?, workingHost: String?) {
        guard let (dto, host): (XtreamSeriesInfoDTO, String) = await fetchWithHostFailover(
            hosts: hosts,
            username: username,
            password: password,
            action: "get_series_info",
            extra: ["series_id": String(series.id)]
        ) else {
            return (nil, nil)
        }

        var seasons: [SeasonEpisodes] = []
        for (seasonKey, list) in dto.episodes ?? [:] {
            let seasonNum = Int(seasonKey) ?? 1
            let mapped = list.compactMap { ep -> EpisodeItem? in
                let epId = ep.id?.value ?? ""
                guard !epId.isEmpty else { return nil }
                let epNum = ep.episodeNum?.value ?? 0
                let rawTitle = ep.title?.value ?? ""
                let title = rawTitle.isEmpty ? "الحلقة \(epNum > 0 ? epNum : 1)" : rawTitle
                let ext = (ep.containerExtension?.value ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "."))
                return EpisodeItem(
                    id: epId,
                    episodeNum: epNum,
                    title: title,
                    ext: ext.isEmpty ? "mp4" : ext,
                    duration: ep.info?.duration?.value.nonEmptyOrNil
                )
            }.sorted { $0.episodeNum < $1.episodeNum }
            if !mapped.isEmpty {
                seasons.append(SeasonEpisodes(id: seasonNum, seasonNumber: seasonNum, episodes: mapped))
            }
        }
        seasons.sort { $0.seasonNumber < $1.seasonNumber }

        let detail = SeriesDetail(
            title: dto.info?.name?.value.nonEmptyOrNil ?? series.name,
            plot: dto.info?.plot?.value.nonEmptyOrNil ?? series.plot,
            posterURL: dto.info?.cover?.value.nonEmptyOrNil ?? series.posterURL,
            seasons: seasons
        )
        return (detail, host)
    }

    func fetchShortEpg(
        hosts: [String],
        username: String,
        password: String,
        streamId: Int
    ) async -> [EpgListing] {
        guard let (dto, _): (XtreamShortEpgDTO, String) = await fetchWithHostFailover(
            hosts: hosts,
            username: username,
            password: password,
            action: "get_short_epg",
            extra: ["stream_id": String(streamId), "limit": "2"]
        ) else {
            return []
        }

        return (dto.epgListings ?? []).prefix(2).enumerated().compactMap { idx, entry in
            let rawTitle = entry.title?.value ?? ""
            let decodedTitle = Self.decodeBase64OrPlain(rawTitle)
            guard !decodedTitle.isEmpty else { return nil }
            let startTxt = Self.formatTimeString(raw: entry.start?.value, epochStr: entry.startTimestamp?.value)
            let endTxt = Self.formatTimeString(raw: entry.end?.value, epochStr: entry.stopTimestamp?.value)
            return EpgListing(
                id: entry.id?.value.nonEmptyOrNil ?? "\(streamId)_\(idx)",
                title: decodedTitle,
                startText: startTxt,
                endText: endTxt
            )
        }
    }

    private static func decodeBase64OrPlain(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if let data = Data(base64Encoded: trimmed, options: .ignoreUnknownCharacters),
           let utf8 = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !utf8.isEmpty {
            return utf8
        }
        return trimmed
    }

    private static func formatTimeString(raw: String?, epochStr: String?) -> String {
        if let epochStr, let ts = TimeInterval(epochStr), ts > 0 {
            let date = Date(timeIntervalSince1970: ts)
            let fmt = DateFormatter()
            fmt.dateFormat = "HH:mm"
            return fmt.string(from: date)
        }
        if let raw, raw.count >= 16, let space = raw.firstIndex(of: " ") {
            let afterSpace = raw[raw.index(after: space)...]
            return String(afterSpace.prefix(5))
        }
        return ""
    }

    static func liveHlsURL(host: String, username: String, password: String, streamId: Int) -> URL? {
        let base = normalizeHost(host)
        return URL(string: "\(base)/live/\(encodeSegment(username))/\(encodeSegment(password))/\(streamId).m3u8")
    }

    static func liveTsURL(host: String, username: String, password: String, streamId: Int) -> URL? {
        let base = normalizeHost(host)
        return URL(string: "\(base)/live/\(encodeSegment(username))/\(encodeSegment(password))/\(streamId).ts")
    }

    static func vodURL(host: String, username: String, password: String, streamId: Int, ext: String) -> URL? {
        let base = normalizeHost(host)
        let cleanExt = ext.trimmingCharacters(in: CharacterSet(charactersIn: ".")).nonEmptyOrNil ?? "mp4"
        return URL(string: "\(base)/movie/\(encodeSegment(username))/\(encodeSegment(password))/\(streamId).\(cleanExt)")
    }

    static func episodeURL(host: String, username: String, password: String, episodeId: String, ext: String) -> URL? {
        let base = normalizeHost(host)
        let cleanExt = ext.trimmingCharacters(in: CharacterSet(charactersIn: ".")).nonEmptyOrNil ?? "mp4"
        return URL(string: "\(base)/series/\(encodeSegment(username))/\(encodeSegment(password))/\(episodeId).\(cleanExt)")
    }

    private func fetchWithHostFailover<T: Decodable>(
        hosts: [String],
        username: String,
        password: String,
        action: String,
        categoryId: String? = nil,
        extra: [String: String] = [:],
        timeoutInterval: TimeInterval = 25
    ) async -> (T, String)? {
        for host in hosts.map(Self.normalizeHost).filter({ !$0.isEmpty }) {
            guard let url = apiURL(
                host: host,
                username: username,
                password: password,
                action: action,
                categoryId: categoryId,
                extra: extra
            ) else { continue }
            var req = URLRequest(url: url)
            req.timeoutInterval = timeoutInterval
            guard let (data, resp) = try? await session.data(for: req),
                  let http = resp as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  let decoded = try? JSONDecoder().decode(T.self, from: data)
            else {
                continue
            }
            return (decoded, host)
        }
        return nil
    }
}

private extension String {
    var nonEmptyOrNil: String? {
        isEmpty ? nil : self
    }
}
