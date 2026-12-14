import Foundation

/// What became of a file downloaded in the MyMiniFactory browser.
public struct MyMiniFactoryFiling: Sendable, Equatable {
    /// The title it was filed under.
    public var title: String
    /// How many PDFs were kept of it.
    public var pdfCount: Int
}

extension LibraryStore {
    /// Adds MyMiniFactory to the library's stores. The browser keeps the sign-in, so nothing is checked here.
    public func addMyMiniFactory() async {
        await signIn(to: .myMiniFactory, with: .browserSignIn)
    }

    /// Files a download made in the MyMiniFactory browser: keeps the PDFs of a zip (or a PDF as it is) in the
    /// folder of its edition, lists the edition and removes `file`. `address` is where the browser downloaded it
    /// from (`/download/<object>?archive_id=<archive>`). Throws `MyMiniFactoryError.noPDFs`, after removing the
    /// file, when there is no PDF in it.
    @discardableResult
    public func fileMyMiniFactoryDownload(
        _ file: URL, from address: URL?, named fileName: String
    ) async throws -> MyMiniFactoryFiling {
        defer { try? FileManager.default.removeItem(at: file) }
        // The demo's data is thrown away when it ends, and the demo talks to no real store.
        guard !isDemo else { throw MyMiniFactoryError.notInDemo }
        let pdfPaths = try await Task.detached { try PDFArchive.pdfPaths(in: file, named: fileName) }.value
        guard !pdfPaths.isEmpty else { throw MyMiniFactoryError.noPDFs(name: fileName) }
        let download = MyMiniFactoryDownload(
            link: address.flatMap(MyMiniFactoryLink.init(url:)), fileName: fileName, pdfPaths: pdfPaths,
            dateAdded: environment.now()
        )
        guard let records = myMiniFactoryRecords else {
            throw SourceUnavailableError(operation: "Keeping \(fileName)", store: LibrarySource.myMiniFactory.label)
        }
        try await records.add(download)
        await markMyMiniFactoryAdded()
        // A sync that read the downloads before this one was added would drop it when it completes; one that
        // starts from now on lists it.
        await syncTasks[.myMiniFactory]?.value
        let entitlement = MyMiniFactoryMapping.entitlement(for: download)
        add(entitlement)
        guard let item = items.first(where: { $0.editions.contains { $0.id == entitlement.packageID } }),
              let edition = item.editions.first(where: { $0.id == entitlement.packageID })
        else { throw MyMiniFactoryError.notListed(name: fileName) }
        let target = locator.target(for: edition, in: item)
        try await place(file, at: target, isArchive: download.isArchive)
        finishDownload(target)
        await drawMissingMyMiniFactoryCovers()
        return MyMiniFactoryFiling(title: item.title, pdfCount: pdfPaths.count)
    }

    /// Gives each MyMiniFactory title without a cover the first page of its PDF, drawn on the device: Scrollkeeper
    /// asks MyMiniFactory for nothing, so there is no other cover. A title the Paizo store describes has its own.
    func drawMissingMyMiniFactoryCovers() async {
        let missing = items.filter { MyMiniFactoryMapping.isMyMiniFactoryKey($0.sku) && !covers.hasCover(sku: $0.sku) }
        var drawn = false
        for item in missing {
            let pdf = item.editions.lazy.flatMap { self.files(in: self.locator.target(for: $0, in: item)) }
                .first { $0.pathExtension.lowercased() == "pdf" }
            guard let pdf else { continue }
            let jpeg = await Task.detached { PDFCover.jpeg(of: pdf) }.value
            guard let jpeg else { continue }
            covers.store(jpeg, sku: item.sku)
            drawn = true
        }
        if drawn { rebuildItems() }
    }

    private var myMiniFactoryRecords: MyMiniFactoryRecords? {
        (providers[.myMiniFactory] as? MyMiniFactoryProvider)?.records
    }

    /// A download from the browser adds MyMiniFactory when it isn't added yet.
    private func markMyMiniFactoryAdded() async {
        if account(for: .myMiniFactory) == .signedOut {
            await addMyMiniFactory()
        }
    }

    /// Lists the entitlement, replacing an earlier one of the same archive.
    private func add(_ entitlement: Entitlement) {
        if let index = snapshot.entitlements.firstIndex(where: {
            $0.source == .myMiniFactory && $0.packageID == entitlement.packageID
        }) {
            snapshot.entitlements[index] = entitlement
        } else {
            snapshot.entitlements.append(entitlement)
        }
        let entitlements = snapshot.entitlements
        persist { try await $0.save(entitlements: entitlements) }
        rebuildItems()
        enqueueMissingMetadata()
    }

    /// Unpacks the PDFs of a zip into the edition's folder, or moves a PDF to its place.
    private func place(_ file: URL, at target: DownloadTarget, isArchive: Bool) async throws {
        let destination = target.localURL
        try await Task.detached {
            if isArchive {
                try ArchiveExtractor.pdfsOnly.extract(file, to: destination)
            } else {
                try FileManager.default.createDirectory(
                    at: destination.deletingLastPathComponent(), withIntermediateDirectories: true
                )
                _ = try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: file, to: destination)
            }
        }.value
    }
}
