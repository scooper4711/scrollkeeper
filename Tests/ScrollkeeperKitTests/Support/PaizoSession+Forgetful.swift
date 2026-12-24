@testable import ScrollkeeperKit
import TablesideAccounts

/// For tests of anything but the refused password: these remember a refusal only as long as they live.
extension PaizoSession {
    init(http: HTTPClient, credentials: CredentialStore, timing: SessionTiming = .live) {
        self.init(http: http, credentials: credentials,
                  refusal: SettingsStore.inMemory().refusedSignIn(to: .paizo), timing: timing)
    }
}

extension PaizoProvider {
    init(http: HTTPClient, credentials: CredentialStore, checkingHTTP: @escaping @Sendable () -> HTTPClient) {
        self.init(http: http, credentials: credentials,
                  refusal: SettingsStore.inMemory().refusedSignIn(to: .paizo), checkingHTTP: checkingHTTP)
    }
}
