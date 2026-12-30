@testable import ScrollkeeperKit
@testable import ScrollkeeperUI
import Testing

/// What the library says while it lists nothing (#225).
@MainActor
@Suite struct EmptyLibraryTests {
    @Test(arguments: [true, false])
    func beforeTheLibraryIsReadItIsOpening(hasAccount: Bool) {
        let harness = hasAccount ? StoreHarness() : StoreHarness(account: nil)
        #expect(EmptyLibraryReason(of: LibraryStore(environment: harness.environment)) == .opening)
    }

    @Test func withoutAnyAccountItSaysSoOnceTheLibraryIsRead() async {
        let store = await StoreHarness(account: nil).makeSyncedStore()
        #expect(EmptyLibraryReason(of: store) == .noAccount)
    }

    @Test func withAnAccountItNeverSaysThatThereIsNone() async {
        let store = await StoreHarness().makeSyncedStore()
        #expect(EmptyLibraryReason(of: store) == .noTitles)
        store.startFullSync()
        #expect(EmptyLibraryReason(of: store) == .firstSync)
        store.cancelSync()
        await store.waitUntilIdle()
    }

    @Test func aDriveThruRPGKeyIsAnAccountToo() async throws {
        let store = await StoreHarness(account: nil).makeSyncedStore()
        store.accounts[.driveThruRPG] = .signedIn(email: "")
        #expect(EmptyLibraryReason(of: store) == .noTitles)
    }
}
