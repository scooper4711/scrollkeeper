import TablesideAccounts

/// The accounts kept between launches, each reached only through its `KeptPassword`.
extension LibraryEnvironment {
    /// Keeps the source's account in `store`, and gives nothing else a way to it.
    mutating func keepAccount(of source: LibrarySource, in store: CredentialStore) {
        passwords[source] = KeptPassword(store: store, refusals: settings.signInRefusals(by: source))
    }

    /// What sends the source's password or application key.
    func password(of source: LibrarySource) -> KeptPassword {
        // Every source gets one in `init`; the fallback only keeps this total.
        passwords[source] ?? KeptPassword(
            store: InMemoryCredentialStore(), refusals: settings.signInRefusals(by: source)
        )
    }

    /// The kept account of `source`. An application key has no email.
    func keptAccount(of source: LibrarySource) -> AccountState {
        guard let email = password(of: source).email else { return .signedOut }
        return .signedIn(email: email == Credentials.applicationKeyAccount ? nil : email)
    }
}
