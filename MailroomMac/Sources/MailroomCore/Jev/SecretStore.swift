import Foundation
import Security

public protocol SecretStore: Sendable {
    func read(_ name: String) throws -> String?
    func write(_ name: String, _ value: String) throws
    func remove(_ name: String) throws
}

/// Secrets stay on this Mac, available only while it is unlocked.
public struct Keychain: SecretStore {
    public init() {}
    private func query(_ name: String) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "com.mailroom.office", kSecAttrAccount: name]
    }
    private func check(_ s: OSStatus) throws {
        if s != errSecSuccess { throw StoreError(description: SecCopyErrorMessageString(s, nil) as String? ?? "Keychain error \(s)") }
    }
    public func read(_ name: String) throws -> String? {
        var q = query(name); q[kSecReturnData] = true
        var out: CFTypeRef?
        let s = SecItemCopyMatching(q as CFDictionary, &out)
        if s == errSecItemNotFound { return nil }
        try check(s)
        return (out as? Data).map { String(decoding: $0, as: UTF8.self) }
    }
    public func write(_ name: String, _ value: String) throws {
        let data = Data(value.utf8)
        let s = SecItemUpdate(query(name) as CFDictionary, [kSecValueData: data] as CFDictionary)
        if s != errSecItemNotFound { return try check(s) }
        var q = query(name); q[kSecValueData] = data; q[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        try check(SecItemAdd(q as CFDictionary, nil))
    }
    public func remove(_ name: String) throws {
        let s = SecItemDelete(query(name) as CFDictionary)
        if s != errSecItemNotFound { try check(s) }
    }
}

public final class MemorySecrets: SecretStore, @unchecked Sendable {
    private let lock = NSLock(); private var values: [String: String] = [:]
    public init() {}
    public func read(_ name: String) throws -> String? { lock.withLock { values[name] } }
    public func write(_ name: String, _ value: String) throws { lock.withLock { values[name] = value } }
    public func remove(_ name: String) throws { _ = lock.withLock { values.removeValue(forKey: name) } }
}
