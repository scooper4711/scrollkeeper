import Foundation
@testable import ScrollkeeperKit
import Testing

/// Holds the stored files to `Tests/StoredFiles`, byte for byte: installed versions must go on reading what a new one
/// writes, and Scrollkeeper for Android keeps its library in the same files. After changing a file's format on purpose,
/// run `RECORD_STORED_FILES=1 swift test --filter recordsTheStoredFiles`.
@Suite struct StoredFileTests {
    private static let isRecording = ProcessInfo.processInfo.environment["RECORD_STORED_FILES"] != nil
    private static let names = ["catalog.json", "metadata.json", "userdata.json", "choices.json", "updatechecks.json"]

    @Test(.enabled(if: !isRecording), arguments: names)
    func theAppWritesTheFileAsStored(name: String) async throws {
        let directory = TemporaryDirectory()
        try await Self.save(in: directory.url)

        // As bytes: two strings are equal even when an accent is stored as one character in one and two in the other.
        let written = try Data(contentsOf: directory.url.appending(path: name))
        #expect(try written == Data(contentsOf: StoredFileSamples.folder.appending(path: name)))
    }

    @Test(.enabled(if: !isRecording))
    func theAppReadsTheStoredFiles() async {
        let repository = LibraryRepository(directory: StoredFileSamples.folder)

        #expect(await repository.load() == StoredFileSamples.snapshot)
        #expect(await repository.loadUpdateChecks() == StoredFileSamples.updateChecks)
        #expect(await repository.unreadableFiles.isEmpty)
    }

    @Test(.enabled(if: isRecording))
    func recordsTheStoredFiles() async throws {
        try await Self.save(in: StoredFileSamples.folder)
    }

    private static func save(in directory: URL) async throws {
        let repository = LibraryRepository(directory: directory)
        let snapshot = StoredFileSamples.snapshot
        try await repository.save(entitlements: snapshot.entitlements)
        try await repository.save(metadata: snapshot.metadata)
        try await repository.save(tags: snapshot.tags)
        try await repository.save(choices: snapshot.choices)
        try await repository.save(updateChecks: StoredFileSamples.updateChecks)
    }
}
