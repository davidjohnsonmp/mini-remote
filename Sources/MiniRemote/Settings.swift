import Foundation
import Security

/// Preferences live in UserDefaults; the password only ever goes to the Keychain.
enum Preferences {
    private static let defaults = UserDefaults.standard

    static var host: String {
        get { defaults.string(forKey: "host") ?? "" }
        set { defaults.set(newValue, forKey: "host") }
    }
    static var user: String {
        get { defaults.string(forKey: "user") ?? "" }
        set { defaults.set(newValue, forKey: "user") }
    }
    static var fullScreen: Bool {
        get { defaults.object(forKey: "fullScreen") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "fullScreen") }
    }
    static var fasterPicture: Bool {
        get { defaults.bool(forKey: "fasterPicture") }
        set { defaults.set(newValue, forKey: "fasterPicture") }
    }
    static var systemShortcuts: Bool {
        get { defaults.bool(forKey: "systemShortcuts") }
        set { defaults.set(newValue, forKey: "systemShortcuts") }
    }
    static var rememberPassword: Bool {
        get { defaults.object(forKey: "rememberPassword") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "rememberPassword") }
    }
}

enum PasswordStore {
    private static let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword,
        kSecAttrService: "MiniRemote",
        kSecAttrAccount: "mac-mini",
    ]

    static func load() -> String? {
        var request = query
        request[kSecReturnData] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ password: String) {
        delete()
        var item = query
        item[kSecValueData] = Data(password.utf8)
        item[kSecAttrLabel] = "Mini Remote"
        SecItemAdd(item as CFDictionary, nil)
    }

    static func delete() {
        SecItemDelete(query as CFDictionary)
    }
}
