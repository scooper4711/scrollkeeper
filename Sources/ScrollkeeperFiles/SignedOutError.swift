import Foundation

/// A download was asked for while signed out of its store.
public struct SignedOutError: Error, Equatable, LocalizedError {
    let name: String
    let store: String

    public init(name: String, store: String) {
        self.name = name
        self.store = store
    }

    public var errorDescription: String? {
        "Downloading \(name) failed: you are signed out of \(store). Sign in under Accounts and try again."
    }
}
