import CryptoKit
import Foundation

enum Ed25519Verifier {
    static func verify(
        publicKeyBase64: String,
        messageUTF8: String,
        signatureBase64: String
    ) -> Bool {
        guard
            let pubData = Data(base64Encoded: publicKeyBase64.trimmingCharacters(in: .whitespacesAndNewlines)),
            let sigData = Data(base64Encoded: signatureBase64.trimmingCharacters(in: .whitespacesAndNewlines)),
            let msgData = messageUTF8.data(using: .utf8),
            pubData.count == 32,
            sigData.count == 64,
            let key = try? Curve25519.Signing.PublicKey(rawRepresentation: pubData)
        else {
            return false
        }
        return key.isValidSignature(sigData, for: msgData)
    }
}
