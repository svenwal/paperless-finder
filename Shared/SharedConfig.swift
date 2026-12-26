import Foundation
import Security

/// Settings shared between the host app and the File Provider extension.
enum SharedConfig {
    static let appGroup = "group.world.walther.paperlessfinder"
    static let domainID = "paperless"
    private static let keychainService = "world.walther.paperlessfinder"
    private static let tokenAccount = "api-token"

    private static func base(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: keychainService,
         kSecAttrAccount as String: account,
         kSecUseDataProtectionKeychain as String: true]
    }

    private static func read(_ account: String) -> String? {
        var q = base(account); q[kSecReturnData as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    private static func write(_ account: String, _ value: String?) {
        SecItemDelete(base(account) as CFDictionary)
        if let value, let data = value.data(using: .utf8) {
            var add = base(account); add[kSecValueData as String] = data
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    // Both values live in the Keychain: the extension can't read app-group UserDefaults on macOS.
    static var serverURL: String? {
        get { read("server-url") }
        set { write("server-url", newValue) }
    }

    static var token: String? {
        get { read(tokenAccount) }
        set { write(tokenAccount, newValue) }
    }

    /// Human-readable state of the shared settings as seen by the calling process (for troubleshooting).
    static func diagnostics(process: String) -> String {
        let q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: tokenAccount,
            kSecUseDataProtectionKeychain as String: true,
            kSecReturnData as String: true,
        ]
        var out: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &out)
        let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?.path ?? "NONE (app group not available)"
        return "\(Date()) [\(process)] serverURL=\(serverURL ?? "nil") keychainStatus=\(status) (\(SecCopyErrorMessageString(status, nil) as String? ?? "?")) groupContainer=\(container)\n"
    }

    static func writeDiagnostics(process: String) {
        guard let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else { return }
        let file = dir.appendingPathComponent("diagnostics.log")
        let line = diagnostics(process: process)
        if let h = try? FileHandle(forWritingTo: file) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
        else { try? line.write(to: file, atomically: true, encoding: .utf8) }
    }
}
