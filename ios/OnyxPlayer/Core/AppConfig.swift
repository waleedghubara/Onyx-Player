import Foundation

enum AppConfig {
    static let apiBaseURL = "https://onyx-api.qahtanabrahem8.workers.dev"
    static let pinnedPublicKeyBase64 = "4lO3U/DfHCNHrwcxNWdVhIFtwY4ZDKEP6csyTH7dMLY="
    static let appId = "tv.onyx.player"
    static let privacyURL = URL(string: "https://onyx-admin-3in.pages.dev/privacy")!
    static let termsURL = URL(string: "https://onyx-admin-3in.pages.dev/terms")!

    static var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }

    private static let installIdKey = "onyx_player_install_id"

    static var installId: String {
        if let existing = UserDefaults.standard.string(forKey: installIdKey), existing.count >= 12 {
            return existing
        }
        let generated = UUID().uuidString
        UserDefaults.standard.set(generated, forKey: installIdKey)
        return generated
    }
}
