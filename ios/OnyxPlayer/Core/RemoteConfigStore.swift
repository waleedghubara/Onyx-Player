import Foundation

struct TenantConfigError: LocalizedError, Equatable {
    let messageAr: String
    var errorDescription: String? { messageAr }
}

@MainActor
final class RemoteConfigStore: ObservableObject {
    @Published private(set) var activeTenantCode: String?
    @Published private(set) var config: OnyxRemoteConfig?
    @Published private(set) var inactiveMessage: String?

    private let activeCodeKey = "onyx_ios_active_tenant_code"
    private let cachedEnvelopeKey = "onyx_ios_cached_signed_envelope"
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
        restoreCachedEnvelope()
    }

    static func normalizeCode(_ raw: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-")
        let filtered = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()
            .unicodeScalars
            .filter { allowed.contains($0) }
        return String(String.UnicodeScalarView(filtered)).prefix(16).description
    }

    static func isValidCode(_ code: String) -> Bool {
        code.count >= 3 && code.count <= 16
    }

    private func restoreCachedEnvelope() {
        guard
            let savedCode = UserDefaults.standard.string(forKey: activeCodeKey),
            !savedCode.isEmpty,
            let data = UserDefaults.standard.data(forKey: cachedEnvelopeKey),
            let envelope = try? JSONDecoder().decode(SignedConfigEnvelope.self, from: data),
            let verified = verifyEnvelope(envelope)
        else {
            return
        }
        activeTenantCode = savedCode
        config = verified
    }

    private func verifyEnvelope(_ envelope: SignedConfigEnvelope) -> OnyxRemoteConfig? {
        guard Ed25519Verifier.verify(
            publicKeyBase64: AppConfig.pinnedPublicKeyBase64,
            messageUTF8: envelope.payload,
            signatureBase64: envelope.signature
        ) else {
            return nil
        }
        guard let payloadData = envelope.payload.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(OnyxRemoteConfig.self, from: payloadData)
    }

    func selectTenantCode(_ rawCode: String) async -> Result<OnyxRemoteConfig, TenantConfigError> {
        let code = Self.normalizeCode(rawCode)
        guard Self.isValidCode(code) else {
            return .failure(TenantConfigError(messageAr: "أدخل كود سيرفر صحيح (3 إلى 16 حرف أو رقم)"))
        }
        guard let url = URL(string: "\(AppConfig.apiBaseURL)/v1/t/\(code)/config?platform=ios") else {
            return .failure(TenantConfigError(messageAr: "رابط السيرفر غير صالح"))
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 12
        req.setValue(AppConfig.appId, forHTTPHeaderField: "X-Onyx-App")
        req.setValue(AppConfig.appVersion, forHTTPHeaderField: "X-Onyx-Version")
        req.setValue(AppConfig.installId, forHTTPHeaderField: "X-Onyx-Install")

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else {
                return .failure(TenantConfigError(messageAr: "تعذر الاتصال بالسيرفر"))
            }
            switch http.statusCode {
            case 200:
                guard
                    let envelope = try? JSONDecoder().decode(SignedConfigEnvelope.self, from: data),
                    let decoded = verifyEnvelope(envelope)
                else {
                    return .failure(TenantConfigError(messageAr: "فشل التحقق من توقيع السيرفر"))
                }
                UserDefaults.standard.set(code, forKey: activeCodeKey)
                UserDefaults.standard.set(data, forKey: cachedEnvelopeKey)
                activeTenantCode = code
                config = decoded
                inactiveMessage = nil
                return .success(decoded)
            case 404:
                return .failure(TenantConfigError(messageAr: "كود السيرفر غير موجود، تأكد منه وحاول مرة ثانية"))
            case 403:
                return .failure(TenantConfigError(messageAr: "هذا السيرفر متوقف حالياً أو انتهى اشتراكه"))
            case 429:
                return .failure(TenantConfigError(messageAr: "محاولات كثيرة، انتظر قليلاً وحاول مرة ثانية"))
            default:
                return .failure(TenantConfigError(messageAr: "خطأ من السيرفر (\(http.statusCode))"))
            }
        } catch {
            return .failure(TenantConfigError(messageAr: "تعذر الاتصال بالسيرفر — تأكد من الإنترنت"))
        }
    }

    func refreshCurrentTenant() async {
        guard let code = activeTenantCode, Self.isValidCode(code) else { return }
        guard let url = URL(string: "\(AppConfig.apiBaseURL)/v1/t/\(code)/config?platform=ios") else { return }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 12
        req.setValue(AppConfig.appId, forHTTPHeaderField: "X-Onyx-App")
        req.setValue(AppConfig.appVersion, forHTTPHeaderField: "X-Onyx-Version")
        req.setValue(AppConfig.installId, forHTTPHeaderField: "X-Onyx-Install")

        guard let (data, resp) = try? await session.data(for: req),
              let http = resp as? HTTPURLResponse else { return }

        if http.statusCode == 403 {
            inactiveMessage = "السيرفر غير فعّال حالياً أو انتهى اشتراكه"
            return
        }
        if http.statusCode == 200,
           let envelope = try? JSONDecoder().decode(SignedConfigEnvelope.self, from: data),
           let decoded = verifyEnvelope(envelope) {
            UserDefaults.standard.set(data, forKey: cachedEnvelopeKey)
            config = decoded
            inactiveMessage = nil
        }
    }

    func clearTenant() {
        activeTenantCode = nil
        config = nil
        inactiveMessage = nil
        UserDefaults.standard.removeObject(forKey: activeCodeKey)
        UserDefaults.standard.removeObject(forKey: cachedEnvelopeKey)
    }
}
