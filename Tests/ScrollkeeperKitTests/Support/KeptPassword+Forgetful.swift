@testable import ScrollkeeperKit
import TablesideAccounts

/// For tests of anything but the refused password: these remember a refusal only as long as they live.
extension KeptPassword {
    static func forgetful(_ credentials: CredentialStore) -> KeptPassword {
        KeptPassword(store: credentials, refusals: SettingsStore.inMemory().signInRefusals(by: .paizo))
    }
}

extension PaizoSession {
    init(http: HTTPClient, credentials: CredentialStore, timing: SessionTiming = .live) {
        self.init(http: http, password: .forgetful(credentials), timing: timing)
    }
}

extension PaizoProvider {
    init(http: HTTPClient, credentials: CredentialStore, checkingHTTP: @escaping @Sendable () -> HTTPClient) {
        self.init(http: http, password: .forgetful(credentials), checkingHTTP: checkingHTTP)
    }
}

extension DriveThruSession {
    init(http: HTTPClient, credentials: CredentialStore, timing: SessionTiming = .live) {
        self.init(http: http, password: .forgetful(credentials), timing: timing)
    }
}
