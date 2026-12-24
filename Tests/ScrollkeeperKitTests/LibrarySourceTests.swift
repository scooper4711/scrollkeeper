import Foundation
import ScrollkeeperFiles
@testable import ScrollkeeperKit
import TablesideShared
import Testing
import TablesideAccounts

@Suite struct LibrarySourceModelTests {
    private let applicationKey = "TEST-APPLICATION-KEY"

    private var driveThruEntitlement: Entitlement {
        var entitlement = Fixtures.entitlement("Book", sku: "DT1")
        entitlement.source = .driveThruRPG
        entitlement.checksum = "0123456789abcdef"
        return entitlement
    }

    @Test func entitlementFromACatalogStoredBeforeSourcesLoadsAsPaizos() throws {
        var stored = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(Fixtures.entitlement("Book"))) as? [String: Any]
        )
        stored["source"] = nil
        stored["checksum"] = nil

        let loaded = try JSONDecoder().decode(Entitlement.self, from: Fixtures.jsonData(stored))

        #expect(loaded.source == .paizo)
        #expect(loaded.checksum.isEmpty)
        #expect(loaded.displayName == "Book")
    }

    @Test func entitlementKeepsItsSourceAndChecksum() throws {
        let entitlement = driveThruEntitlement
        let loaded = try JSONDecoder().decode(Entitlement.self, from: JSONEncoder().encode(entitlement))
        #expect(loaded == entitlement)
        #expect(loaded.source == .driveThruRPG)
    }

    @Test func sourceWrittenByANewerVersionIsReadAsPaizos() throws {
        let sources = try JSONDecoder().decode([LibrarySource].self, from: Data(#"["driveThruRPG","later"]"#.utf8))
        #expect(sources == [.driveThruRPG, .paizo])
    }

    @Test(arguments: [
        (LibrarySource.paizo, "Paizo", "store.paizo.com", "password"),
        (LibrarySource.driveThruRPG, "DriveThruRPG", "api.drivethrurpg.com", "application key")
    ])
    func eachSourceHasItsNameAndKeychainServer(source: LibrarySource, label: String, server: String, secret: String) {
        #expect(source.label == label)
        #expect(source.keychainServer == server)
        #expect(source.secretName == secret)
    }

    @Test func applicationKeyIsStoredAsThePasswordOfAFixedAccount() {
        let key = Credentials.applicationKey(applicationKey)
        #expect(key.isApplicationKey && key.isComplete)
        #expect(key.password == applicationKey)
        #expect(!FakePaizo.account.isApplicationKey)
        #expect(!Credentials.applicationKey("").isComplete)
    }

    @Test func remoteFileComesFromItsEntitlementsSource() {
        #expect(RemoteFile(entitlement: driveThruEntitlement).source == .driveThruRPG)
        #expect(RemoteFile(entitlement: Fixtures.entitlement("Book")).source == .paizo)
    }

    @Test func fullSyncIsRememberedPerSourceAndPaizoKeepsItsOldKey() {
        let storage = InMemorySettingsStorage()
        let settings = SettingsStore(storage: storage)

        settings.markFullSyncCompleted(for: .paizo)
        #expect(settings.hasCompletedFullSync(for: .paizo))
        #expect(storage.object(forKey: "hasCompletedFullSync") as? Bool == true)
        #expect(!settings.hasCompletedFullSync(for: .driveThruRPG))

        settings.markFullSyncCompleted(for: .driveThruRPG)
        settings.forgetFullSync(for: .paizo)
        #expect(settings.hasCompletedFullSync(for: .driveThruRPG))
        #expect(!settings.hasCompletedFullSync(for: .paizo))
    }

    @Test func eachSourceHasItsOwnCredentialStore() throws {
        let paizo = MemoryCredentialStore(FakePaizo.account)
        let environment = LibraryEnvironment(
            http: StubHTTPClient(), credentials: paizo,
            dataDirectory: FileManager.default.temporaryDirectory, settings: .inMemory(),
            removal: DownloadRemoval(moveToTrash: nil)
        )
        try environment.credentials(for: .driveThruRPG).save(.applicationKey(applicationKey))

        #expect(environment.paizoPassword.email == FakePaizo.account.email)
        #expect(environment.credentials(for: .driveThruRPG).load() == .applicationKey(applicationKey))
        #expect(paizo.load() == FakePaizo.account)
    }
}
