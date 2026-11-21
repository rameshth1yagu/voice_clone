import Foundation
import Observation
import Security

/// App-wide settings and the current connection to the voice server.
@Observable
final class AppState {
    static let defaultServerURL = "http://192.168.5.40:8000"

    var serverURLString: String {
        didSet { UserDefaults.standard.set(serverURLString, forKey: Keys.serverURL); rebuildService() }
    }

    var apiKey: String {
        didSet { Keychain.save(apiKey, for: Keys.apiKey); rebuildService() }
    }

    var demoMode: Bool {
        didSet { UserDefaults.standard.set(demoMode, forKey: Keys.demoMode); rebuildService() }
    }

    private(set) var service: VoiceService

    /// Changes whenever the connection changes, so screens can reload.
    var connectionID: String { "\(demoMode)|\(serverURLString)|\(apiKey)" }

    @ObservationIgnored private let demo: DemoVoiceService

    init() {
        let defaults = UserDefaults.standard
        let url = defaults.string(forKey: Keys.serverURL) ?? Self.defaultServerURL
        let key = Keychain.read(Keys.apiKey) ?? ""
        let demoMode = defaults.bool(forKey: Keys.demoMode)
        let demo = DemoVoiceService()
        self.demo = demo
        serverURLString = url
        apiKey = key
        self.demoMode = demoMode
        service = demoMode ? demo : ServerVoiceService(baseURL: Self.parse(url), apiKey: key)
    }

    /// True when the address points at this home network (private IP, .local, or localhost).
    /// Used to warn before audio would be sent anywhere else.
    var serverIsOnLocalNetwork: Bool {
        guard let host = Self.parse(serverURLString)?.host()?.lowercased() else { return false }
        if host == "localhost" || host.hasSuffix(".local") { return true }
        let octets = host.split(separator: ".").compactMap { Int($0) }
        guard octets.count == 4 else { return false }
        switch (octets[0], octets[1]) {
        case (10, _), (192, 168), (127, _): return true
        case (172, 16...31): return true
        default: return false
        }
    }

    private func rebuildService() {
        service = demoMode ? demo : ServerVoiceService(baseURL: Self.parse(serverURLString), apiKey: apiKey)
    }

    private static func parse(_ string: String) -> URL? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme == "http" || url.scheme == "https",
              url.host() != nil else { return nil }
        return url
    }

    private enum Keys {
        static let serverURL = "serverURL"
        static let apiKey = "apiKey"
        static let demoMode = "demoMode"
    }
}

/// Minimal Keychain wrapper so the access key isn't stored in plain UserDefaults.
enum Keychain {
    private static let service = "VoiceClone"

    static func read(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ value: String, for account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return }
        var item = query
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }
}
