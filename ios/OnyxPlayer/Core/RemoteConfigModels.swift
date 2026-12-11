import Foundation

struct SignedConfigEnvelope: Codable {
    let payload: String
    let signature: String
    let signedAt: Int64?
}

struct RemoteHostEntry: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let url: String
    let enabled: Bool
    let priority: Int
}

struct RemoteMaintenance: Codable, Equatable {
    var on: Bool = false
    var message: String = ""
}

struct RemoteFeatures: Codable, Equatable {
    var tmdb: Bool = true
    var downloads: Bool = false
    var showUsernames: Bool = false
}

struct TenantThemeConfig: Codable, Equatable {
    var primaryColor: String = "#c9a96e"
    var accentColor: String = "#e2c48d"
    var bgColor: String = "#0a0a0b"
}

struct TenantBrandConfig: Codable, Equatable {
    var code: String = "ONYX"
    var name: String = "Onyx Player"
    var displayName: String = "Onyx Player"
    var logoUrl: String = ""
    var theme: TenantThemeConfig = TenantThemeConfig()
    var iosReviewMode: Bool = false
}

struct RemotePlatformEntry: Codable, Identifiable, Equatable {
    let id: String
    let nameAr: String
    let mark: String
    let color: String?
    let enabled: Bool?
    let priority: Int?
}

struct OnyxRemoteConfig: Codable, Equatable {
    var version: Int = 1
    var hosts: [RemoteHostEntry] = []
    var minVersion: String = "1.0.0"
    var latestVersion: String = "1.0.0"
    var maintenance: RemoteMaintenance = RemoteMaintenance()
    var features: RemoteFeatures = RemoteFeatures()
    var platforms: [RemotePlatformEntry]? = nil
    var tenant: TenantBrandConfig? = nil

    var enabledOrderedHosts: [RemoteHostEntry] {
        hosts
            .filter { $0.enabled && !$0.url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted {
                if $0.priority != $1.priority { return $0.priority < $1.priority }
                return $0.id < $1.id
            }
    }
}
