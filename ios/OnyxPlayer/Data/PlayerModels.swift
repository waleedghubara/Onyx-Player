import Foundation

struct ServerConnection: Codable, Equatable, Sendable {
    let tenantCode: String
    let activeHost: String
}

struct MediaCategory: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let name: String
}

struct CategoryCacheSnapshot: Codable, Sendable {
    let tenantCode: String
    let liveCategories: [MediaCategory]
    let vodCategories: [MediaCategory]
    let seriesCategories: [MediaCategory]
}

struct LiveChannel: Identifiable, Hashable, Codable, Sendable {
    let id: String
    let streamId: Int
    let name: String
    let categoryId: String
    let iconURL: String?
}

struct VodItem: Identifiable, Hashable, Codable, Sendable {
    let id: Int
    let name: String
    let categoryId: String
    let posterURL: String?
    let ext: String
    let rating: String?
}

struct SeriesItem: Identifiable, Hashable, Codable, Sendable {
    let id: Int
    let name: String
    let categoryId: String
    let posterURL: String?
    let plot: String?
    let rating: String?
}

struct EpisodeItem: Identifiable, Hashable, Sendable {
    let id: String
    let episodeNum: Int
    let title: String
    let ext: String
    let duration: String?
}

struct SeasonEpisodes: Identifiable, Hashable, Sendable {
    let id: Int
    let seasonNumber: Int
    let episodes: [EpisodeItem]
}

struct SeriesDetail: Equatable, Sendable {
    let title: String
    let plot: String?
    let posterURL: String?
    let seasons: [SeasonEpisodes]
}

enum PlaybackMediaKind: String, Codable, Sendable {
    case live
    case vod
    case series
}

struct ContinueWatchingSeed: Equatable, Sendable {
    let id: String
    let title: String
    let kind: PlaybackMediaKind
    let posterURL: String?
    let vodStreamId: Int?
    let vodExt: String?
    let episodeId: String?
    let episodeExt: String?
    let seriesItem: SeriesItem?
}

struct ContinueWatchingEntry: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let kind: PlaybackMediaKind
    let posterURL: String?
    let vodStreamId: Int?
    let vodExt: String?
    let episodeId: String?
    let episodeExt: String?
    let seriesItem: SeriesItem?
    let positionSeconds: Double
    let durationSeconds: Double
    let updatedAt: TimeInterval
}

struct EpgListing: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let startText: String
    let endText: String
}

struct PlaybackRequest: Identifiable, Equatable, Sendable {
    let id = UUID()
    let title: String
    let candidateURLs: [URL]
    let kind: PlaybackMediaKind
    let startPositionSeconds: Double
    let resumeSeed: ContinueWatchingSeed?
}

struct FavoriteEntry: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let kind: PlaybackMediaKind
    let posterURL: String?
    let liveStreamId: Int?
    let vodStreamId: Int?
    let vodExt: String?
    let seriesItem: SeriesItem?
}
