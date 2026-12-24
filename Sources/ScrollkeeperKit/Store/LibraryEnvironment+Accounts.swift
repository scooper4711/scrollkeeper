import TablesideAccounts

/// The accounts kept between launches. Paizo's password is reached only through `paizoPassword`.
extension LibraryEnvironment {
    /// Where the account of a source other than Paizo is kept.
    func credentials(for source: LibrarySource) -> CredentialStore {
        // Every other source gets a store in `init`; the fallback only keeps this total.
        credentialStores[source] ?? InMemoryCredentialStore()
    }

    /// The kept account of `source`. An application key has no email.
    func keptAccount(of source: LibrarySource) -> AccountState {
        guard source != .paizo else {
            return paizoPassword.email.map { .signedIn(email: $0) } ?? .signedOut
        }
        guard let kept = credentials(for: source).load(), kept.isComplete else { return .signedOut }
        return .signedIn(email: kept.isApplicationKey ? nil : kept.email)
    }

    /// True when another application key is kept for the source.
    func keepsAnotherKey(than key: Credentials, for source: LibrarySource) -> Bool {
        guard key.isApplicationKey, let kept = credentials(for: source).load() else { return false }
        return kept != key
    }

    /// Keeps an account its source has accepted.
    func keep(_ credentials: Credentials, for source: LibrarySource) async throws {
        if source == .paizo {
            try await paizoPassword.keep(credentials)
        } else {
            try self.credentials(for: source).save(credentials)
        }
    }

    func removeAccount(of source: LibrarySource) async throws {
        if source == .paizo {
            try await paizoPassword.forget()
        } else {
            try credentials(for: source).delete()
        }
    }
}
