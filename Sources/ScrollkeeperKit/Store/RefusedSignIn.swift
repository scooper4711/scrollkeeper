import TablesideShared

/// Remembers that a store has refused the kept password, which then isn't sent again until the user signs in (#189).
/// Only a yes or no is stored, under `key`; missing means no.
public struct RefusedSignIn: Sendable {
    private let storage: any SettingsStorage
    private let key: String

    public init(storage: any SettingsStorage, key: String) {
        self.storage = storage
        self.key = key
    }

    public var isSet: Bool { storage.object(forKey: key) as? Bool ?? false }

    public func set() {
        storage.set(true, forKey: key)
    }

    public func clear() {
        storage.removeObject(forKey: key)
    }
}
