import CryptoKit
import Foundation
import UIKit

@MainActor
final class TelemetryClient {
    private let session: URLSession
    private var heartbeatTask: Task<Void, Never>?

    init(session: URLSession = .shared) {
        self.session = session
    }

    static func clientUserHash(username: String?) -> String {
        let clean = (username ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !clean.isEmpty else { return "" }
        let digest = SHA256.hash(data: Data("onyx-v1:\(clean)".utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    static func platformCode() -> String {
        UIDevice.current.userInterfaceIdiom == .pad ? "ios_ipad" : "ios_phone"
    }

    func startForegroundHeartbeat(provider: @escaping @MainActor () -> (tenantCode: String, username: String?, hostId: String, state: String)) {
        stopHeartbeat()
        heartbeatTask = Task {
            while !Task.isCancelled {
                let info = provider()
                await sendHeartbeat(
                    tenantCode: info.tenantCode,
                    username: info.username,
                    hostId: info.hostId,
                    state: info.state
                )
                try? await Task.sleep(nanoseconds: 120_000_000_000)
            }
        }
    }

    func stopHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
    }

    private func sendHeartbeat(
        tenantCode: String,
        username: String?,
        hostId: String,
        state: String
    ) async {
        guard let url = URL(string: "\(AppConfig.apiBaseURL)/v1/heartbeat") else { return }
        let body: [String: Any] = [
            "install_id": AppConfig.installId,
            "user_hash": Self.clientUserHash(username: username),
            "tenant_code": tenantCode.isEmpty ? "ONYX" : tenantCode,
            "platform": Self.platformCode(),
            "app_version": AppConfig.appVersion,
            "host_id": hostId,
            "state": state,
        ]
        guard let jsonData = try? JSONSerialization.data(withJSONObject: body) else { return }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpBody = jsonData
        req.timeoutInterval = 10
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(AppConfig.appId, forHTTPHeaderField: "X-Onyx-App")
        req.setValue(AppConfig.appVersion, forHTTPHeaderField: "X-Onyx-Version")

        _ = try? await session.data(for: req)
    }
}
