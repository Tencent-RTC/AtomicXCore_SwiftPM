import CryptoKit
import Foundation
import zlib

// For local testing only. In production, request a UserSig from your server.
let SDKAPPID = 0
let SECRETKEY = ""

enum GenerateTestUserSig {
    static func genTestUserSig(identifier: String) -> String {
        guard SDKAPPID > 0, !SECRETKEY.isEmpty, !identifier.isEmpty else { return "" }
        let now = Int(Date().timeIntervalSince1970)
        let expiry = 86400
        let content = "TLS.identifier:\(identifier)\nTLS.sdkappid:\(SDKAPPID)\nTLS.time:\(now)\nTLS.expire:\(expiry)\n"
        let key = SymmetricKey(data: Data(SECRETKEY.utf8))
        let signature = HMAC<SHA256>.authenticationCode(for: Data(content.utf8), using: key)
        let payload: [String: Any] = [
            "TLS.ver": "2.0",
            "TLS.identifier": identifier,
            "TLS.sdkappid": SDKAPPID,
            "TLS.time": now,
            "TLS.expire": expiry,
            "TLS.sig": Data(signature).base64EncodedString()
        ]
        guard let json = try? JSONSerialization.data(withJSONObject: payload) else { return "" }
        let bytes = [UInt8](json)
        var length = compressBound(uLong(bytes.count))
        var compressed = [UInt8](repeating: 0, count: Int(length))
        guard compress(&compressed, &length, bytes, uLong(bytes.count)) == Z_OK else { return "" }
        return Data(compressed.prefix(Int(length))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "*")
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: "=", with: "_")
    }
}
