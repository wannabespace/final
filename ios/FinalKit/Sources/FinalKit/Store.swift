import Foundation
import CryptoKit
import Security

/// The device's own ssh key, made on first use and kept in the Keychain, never leaving this
/// device: only its public half is shown, to add to a machine's authorized_keys.
public enum KeyStore {
    static let service = "com.wannabespace.final.ssh"
    static let account = "ed25519"

    public static func key() -> Curve25519.Signing.PrivateKey {
        #if DEBUG
        // The simulator may be handed a key file of the Mac it runs on (README: testing).
        if let path = ProcessInfo.processInfo.environment["FINAL_KEY_FILE"] ?? UserDefaults.standard.string(forKey: "FinalKeyFile"),
           let pem = try? String(contentsOfFile: path, encoding: .utf8), let k = DeviceKey.fromOpenSSH(pem) { return k }
        #endif
        if let raw = read(), let k = try? Curve25519.Signing.PrivateKey(rawRepresentation: raw) { return k }
        let k = DeviceKey.make()
        save(k.rawRepresentation)
        return k
    }

    public static func publicLine() -> String { DeviceKey.authorizedLine(key(), comment: "final@iphone") }

    private static func read() -> Data? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account, kSecReturnData as String: true]
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    private static func save(_ data: Data) {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account,
                                kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        SecItemDelete(q as CFDictionary)
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// Machines' keys as this device first trusted them.
public struct KnownHosts: HostKeys {
    public init() {}
    static var all: [String: String] {
        get { (UserDefaults.standard.dictionary(forKey: "knownHosts") as? [String: String]) ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "knownHosts") }
    }
    public func known(_ host: String) -> String? { Self.all[host] }
    public static func trust(_ host: String, _ key: String) { all[host] = key }
}

/// What the app keeps on the device: the machines used before, the projects opened on each, the
/// recent model picks, and each chat's draft.
public enum Kept {
    public struct Machine: Codable, Equatable, Sendable, Identifiable {
        public var address: String
        public var provider: Provider
        public var projects: [String] = []
        /// One a Mac's Final gave this phone (Devices.swift): the name it has there, the machine whose server
        /// said so, and the one it is reached through when only that one can.
        public var title: String?
        public var by: String?
        public var through: String?
        public var id: String { address }
        public init(address: String, provider: Provider, projects: [String] = [], title: String? = nil, by: String? = nil, through: String? = nil) {
            self.address = address; self.provider = provider; self.projects = projects; self.title = title; self.by = by; self.through = through
        }
        public var name: String { title.flatMap { $0.isEmpty ? nil : $0 } ?? remote.name }
        public var remote: Remote { Remote(address: address) ?? Remote(host: address) }
    }

    public struct Draft: Codable, Equatable, Sendable {
        public var text = ""
        public var images: [String] = []
        public var pastes: [String] = []
        public init(text: String = "", images: [String] = [], pastes: [String] = []) { self.text = text; self.images = images; self.pastes = pastes }
        public var isEmpty: Bool { text.isEmpty && images.isEmpty && pastes.isEmpty }
    }

    /// This phone's name, as it says who it is.
    public nonisolated(unsafe) static var deviceName = "iPhone"
    /// The app's version, told beside it.
    public nonisolated(unsafe) static var version = ""

    static func load<T: Decodable>(_ key: String, _ fallback: T) -> T {
        guard let d = UserDefaults.standard.data(forKey: key), let v = try? JSONDecoder().decode(T.self, from: d) else { return fallback }
        return v
    }

    static func save<T: Encodable>(_ key: String, _ value: T) {
        if let d = try? JSONEncoder().encode(value) { UserDefaults.standard.set(d, forKey: key) }
    }

    public static var machines: [Machine] {
        get { load("machines", []) }
        set { save("machines", newValue) }
    }

    /// A machine kept, by its name; one that is not, by its address's.
    public static func name(_ address: String) -> String { (machines.first { $0.address == address } ?? Machine(address: address, provider: .ssh)).name }

    /// Forgets a machine: it leaves the list and its key is trusted no more, so one set up again
    /// (a new key) is asked about once, not refused for good.
    public static func forget(_ address: String) {
        machines.removeAll { $0.address == address }
        KnownHosts.all[Machine(address: address, provider: .ssh).remote.hostID] = nil
    }

    /// The last four model picks, newest first.
    public static var recentModels: [String] {
        get { load("recentModels", []) }
        set { save("recentModels", Array(newValue.prefix(4))) }
    }

    public static var lastModel: String {
        get { UserDefaults.standard.string(forKey: "lastModel") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "lastModel") }
    }

    /// A model picked: the last pick, and the first of the recent ones.
    public static func use(_ pick: String) {
        lastModel = pick
        recentModels = [pick] + recentModels.filter { $0 != pick }
    }

    public static func draft(_ key: String) -> Draft { load("draft." + key, Draft()) }
    public static func setDraft(_ key: String, _ d: Draft) {
        if d.isEmpty { UserDefaults.standard.removeObject(forKey: "draft." + key) } else { save("draft." + key, d) }
    }


    /// Where pasted and picked images wait before they are sent.
    public static var images: URL {
        let u = made().appendingPathComponent("images", isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    /// Where files brought from machines are kept, a folder each (Copies.swift).
    public static var copies: URL { folder("copies") }

    private static func folder(_ name: String) -> URL {
        let u = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
}
