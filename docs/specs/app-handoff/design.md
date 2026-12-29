# App Handoff — Design

## Overview

The contract between Scrollkeeper and a requesting app is a JSON file and a
URL. Requesting apps do not link `ScrollkeeperKit`; credentials,
downloads and the Paizo rate limits stay inside Scrollkeeper.

```
Mapsmith                     Scrollkeeper
 search ── reads ──▶ library.json in the shared folder (Library list, below)
 pick   ── opens ──▶ scrollkeeper://open?sku=PZO31005&app=mapsmith
                      → find the title, pick the edition
                      → download through the queue when missing or outdated
                      → NSWorkspace.open(files, withApplicationAt: Mapsmith)
```

This document is the source of truth for the formats. Mapsmith's design
refers here.

## Map index (`Sharing/MapIndex.swift`)

Only Mapsmith 1.1 and earlier read this file; the library list replaced it.

```json
{
  "formatVersion": 1,
  "generatedAt": "2026-10-15T18:00:00Z",
  "titles": [
    { "sku": "PZO31005", "title": "Pathfinder Flip-Mat Classics: Forest",
      "series": "Flip-Mat Classics", "number": null, "downloaded": false }
  ]
}
```

- `MapIndex.make(from:)` keeps titles whose `classification.productLine` is
  `.maps` and that have a quick-downloadable edition (`Edition.isQuickDownloadable`),
  sorted by `titleSortKey`. `series` is omitted when empty.
- `downloaded` is true when the title is in `downloadedItemIDs` and not in
  `outdatedItemIDs`: then an open request needs no download.
- `LibraryStore.writeMapIndexIfChanged()`, called from `refreshDownloadedItems()`
  (which runs after every rebuild and every finished download),
  compares the new entries with those it last wrote; when they differ it
  queues an atomic write through the store's `persist` queue. Nothing is
  written while the catalog is empty, so Mapsmith can tell "not synced yet"
  from "no maps".
- The location is defined once, `MapIndex.fileName` under
  `LibraryEnvironment.sharedDirectory` (`<dataDirectory>/Shared`). In demo
  mode the data folder is temporary, so demo titles never reach Mapsmith.
- Dates are encoded as ISO 8601; keys are stable and new fields may be added
  without a version change. A change that breaks readers raises
  `formatVersion`.

## Open request (`Sharing/HandoffRequest.swift`)

`HandoffRequest(url:)` parses the URL and throws `HandoffError` for anything
other than scheme `scrollkeeper`, a host naming a `HandoffAction` (`open`,
`download` or `index`), a non-empty `sku` (except for `index`) and a known `app`. `HandoffApp` is the allowlist: each case carries the bundle identifier
to open the files with and the file types it accepts.

| Key | Bundle identifier | Accepts |
|---|---|---|
| `mapsmith` | `io.github.scooper4711.Mapsmith` | PDF, images |
| `pluck` | `io.github.scooper4711.Pluck` | PDF |
| `fieldguide` | `io.github.scooper4711.FieldGuide` | PDF |

`HandoffApp.canOpen(_:)` says whether an edition's download suits the app: a
file of an accepted type, or a zip of documents.

## Title index (`Sharing/TitleIndex.swift`)

The format of the map index, with a `kind` (the product type's label) on each
entry. `HandoffApp.lists(_:)` picks the titles an app lists: maps for Mapsmith,
every title for Pluck. `handoffIndex(for:)` waits for `isLoaded`, refuses with `.noCatalog`
while there are no titles, writes `TitleIndex.entries(from:downloaded:for:)`
to `LibraryEnvironment.titleIndexURL(for:)` and returns it; a failed write is
`.indexNotWritten`. `removeTitleIndexes()` deletes them for every `HandoffApp` (3.7).
`scripts/build-app.sh` exports the file's type in
`UTExportedTypeDeclarations`.

## Resolving a request (`Store/LibraryStore+Handoff.swift`)

`handoffFiles(for:) async throws -> [URL]`:

1. A link can arrive while the app is starting, so it first waits for
   `isLoaded` (set by `start()` once the stored catalog and account are read).
   Unknown SKU → `.titleNotFound`, or `HandoffError.signedOut` when no store has an account. When the title's
   store (`LibrarySource(titleKey:)`) has none, `missingAccount` names it, except MyMiniFactory, for which no
   account can be added. A known title
   is not asked for its account here: a store that needs one says so when the download fails.
2. `handoffTarget(for:)` takes the quick action's `open` target unless it is
   outdated, else its `download` target; neither → `.noEdition`.
3. When the target is missing or outdated it calls `download(_:)` and waits:
   while the target's state is pending it awaits the target's own task, or any
   running task while it waits its turn. A `.failed` or `.interrupted` state
   afterwards → `.downloadFailed`; cancelled → `.cancelled`.
4. `HandoffApp.filesToSend(from:)` over `files(in:)`: the accepted types, and
   of those only the PDFs when there are any; none → `.noAcceptedFiles`.

## Status (`Sharing/HandoffStatus.swift`)

`HandoffApp.statusScheme` names the scheme an app takes status links in (`pluck`,
`mapsmith`). `HandoffStatus` (`downloading(fraction)`,
`failed(reason)`, `done`) builds the link; `HandoffStatusThrottle` lets through a
changed state or a whole-percent step; `LibraryStore.handoffStatus(for:)` reads
the state of the download the request waits for. While `handoffFiles` waits,
`HandoffHandler` polls it every 250 ms and opens each link through
`NSWorkspace` with `activates = false`.

## App glue (macOS, `ScrollkeeperUI`)

- `scripts/build-app.sh` declares the `scrollkeeper` URL scheme in
  `CFBundleURLTypes`.
- The iPad app declares the same scheme in `ios/Info.plist`, which Xcode
  merges into the Info.plist it generates (2.9). `PadHandoffHandler`, on the
  library window, reads it with `onOpenURL`; its
  `handlesExternalEvents(preferring:allowing:)` has the open window take the
  link, so none opens for it. It ignores an unrecognized link and an index
  request, selects the requested title and awaits `handoffFiles`, discarding
  the files, and shows a `HandoffError` in an alert.
- On the Mac, `HandoffError.appNotInstalled` carries the `HandoffApp`, and its
  alert offers **View in App Store**, opening `HandoffApp.appStoreURL`
  (`macappstore://apps.apple.com/app/id…`, 2.7). When the app is installed but macOS can't open the
  files in it, `.openFailed` says so with macOS's reason, and offers no page.
- The Mac `AppDelegate` owns the `LibraryStore`, starts it at launch and takes
  the links in `application(_:open:)`, so a request is answered whether or not
  a library window is open, including the one that launched the app. The
  window group has `.handlesExternalEvents(matching: [])`, so SwiftUI opens no
  window for a link (it would otherwise open a second window when a link
  launches the app, and drop a link that arrives before the window exists).
- `HandoffCoordinator` handles each link: it sends an index request's file to
  the app with `handoffIndex`; for other requests it asks for the title to be
  selected (open requests only), awaits `handoffFiles`, looks up the
  requesting app with `NSWorkspace.urlForApplication(withBundleIdentifier:)`
  and opens the files with it. `HandoffHandler`, a view modifier on the library
  window, selects the title and shows failures as an alert.

## Sandboxing

All the Tableside Toolkit apps run in the App Sandbox. The URL handoff and the
file opening work there: Launch Services gives the receiving app access to the
files it is asked to open. That is why a sandboxed app gets its list as a
title index handed over by an index request, not by reading `maps.json` from
Scrollkeeper's folder, which it cannot. `maps.json` is still written, but
Mapsmith 1.1 and earlier, which read it from outside the sandbox, no longer
find it once Scrollkeeper's data folder moves into its container; it can go.

`Resources/Scrollkeeper.entitlements` turns on the sandbox, network access
(paizo.com, covers, DriveThruRPG), read-write access to a folder the user
picks and its app-scoped bookmark, and the App Group below.

### Shared download folder (requirements 5)

The apps that import many titles at once read Scrollkeeper's downloads
directly; asking for each title through the handoff would be too slow for
them. In the sandbox that needs a folder both sides may reach:

- **App Group.** Scrollkeeper, Mapsmith, Pluck, Pawn Shop, Field Guide and Turnkeeper get the
  `com.apple.security.application-groups` entitlement for one group,
  `<team ID>.io.github.scooper4711.tableside`. On the Mac the identifier must
  start with the team ID, and the apps must be signed by that team; an
  ad-hoc-signed app is refused or prompts for access to other apps' data. The
  team ID is not committed: the entitlements say `TEAM_ID`, and
  `scripts/build-app.sh` puts in the team of the Developer ID certificate in
  the keychain (or `TEAM_ID` from the environment). An ad hoc build
  (`SIGNING_IDENTITY=-`, or no certificate) leaves the group out.
- **Finding the group.** tabletop-kit's `TablesideShared`, which every
  toolkit app uses for this, gives `ToolkitGroup.scrollkeeperFolder()`: it
  reads the groups from the app's own entitlements
  (`SecTaskCopyValueForEntitlement`), so the code needs no team ID either,
  picks the one ending in `.io.github.scooper4711.tableside`, and returns
  `~/Library/Group Containers/<group>/Scrollkeeper/`. On iOS it takes the
  fixed `group.io.github.scooper4711.tableside`, which the iOS app's
  `ios/Scrollkeeper.entitlements` names (scrollkeeper#52). `live()` keeps it
  as `LibraryEnvironment.toolkitFolder`. Downloads go
  to its `Files/` and covers to its `Covers/` (`coversDirectory`). With no
  group (an ad hoc build, the tests) it returns nil, and
  `LibraryEnvironment.live()` keeps `<data folder>/Files` (on iOS, the
  Documents folder) and `<data folder>/Covers`.
- **Moving the downloads.** `container-migration.plist` moves
  `${ApplicationSupport}/Scrollkeeper` and the preferences into Scrollkeeper's
  own container at the first sandboxed launch. `live()` then calls
  `useToolkitFolder(_:)`, which asks `FolderMove.destination(legacy:shared:)`
  for the downloads and the covers in turn: when the old folder holds files
  and the shared one holds none (hidden files aside), it moves each item of
  the one into the other with `FileManager.moveItem`, leaving the old folder
  empty (an iPad's Documents folder can't itself be moved).
  The moves are renames on the same volume, so a library of several
  gigabytes moves at once. If one fails, the items already moved go back and
  the old folder stays the default download folder; once the shared folder
  has files, the old one is left alone.
- **Chosen folder.** A folder the user chose is kept as a security-scoped
  bookmark (`ChosenDownloadFolder`, 5.4a of the library-manager requirements),
  made while the app still runs outside the sandbox, so it stays reachable
  after the switch.
- **Readers.** Each importing app looks for `Scrollkeeper/Files` in the group
  container first and keeps its folder picker, with a remembered bookmark, as
  the fallback (5.5). Readers never write there.

### Library list (`Sharing/LibraryIndex.swift`, requirements 6)

The format is `ScrollkeeperLibrary` in tabletop-kit's `TablesideShared`
(`docs/specs/tableside-shared` there), so Scrollkeeper writes with the same
`Codable` types the readers decode, along with their version check, choice of
files to open and change observer. Scrollkeeper adds only the writing.

```json
{
  "formatVersion": 1,
  "generatedAt": "2026-11-07T18:00:00Z",
  "downloadFolder": { "isShared": true },
  "titles": [
    { "sku": "PZO90150", "title": "Abomination Vaults", "kind": "Adventure Paths",
      "gameSystem": "Pathfinder 2E", "series": "Abomination Vaults", "number": 150,
      "levels": { "lowest": 1, "highest": 4 }, "cover": "Covers/PZO90150.jpg",
      "downloaded": true,
      "editions": [
        { "name": "Pathfinder Adventure Path #150 PDF - Single File", "kind": "Single File",
          "path": "Abomination Vaults/Pathfinder Adventure Path #150 PDF - Single File.pdf",
          "isFolder": false, "downloaded": true, "outdated": false }
      ] }
  ]
}
```

- `library.json` in the toolkit folder (`LibraryEnvironment.libraryIndexURL`,
  nil without a toolkit folder). Keys are sorted, optional ones are left out
  when empty, and new fields may be added without a version change; a change
  that breaks readers raises `formatVersion`.
- `LibraryIndexBuilder.titles(from:)` keeps the titles with an
  `isQuickDownloadable` edition, in `titleSortKey` order, and lists those
  editions. `path` is the edition's `FileLocator` target relative to the
  download folder. Only the editions of titles in `downloadedItemIDs` are
  looked for on disk, so a write in a large library stays quick. `cover` is
  set when the covers are in the toolkit folder and `CoverStore.storedFileNames()`
  (one listing of the folder) holds the title's file.
- `downloadFolder.isShared` is true when the download folder is the toolkit
  folder's `Files`; otherwise `path` gives the folder in use.
- `LibraryStore.writeLibraryIndexIfChanged()` runs from
  `refreshDownloadedItems()`, after `writeMapIndexIfChanged()`. It compares the
  new list with the last one written (`hasSameContents(as:)`, which ignores
  `generatedAt`), and queues an atomic write through the `persist` queue
  followed by the Darwin notification
  `io.github.scooper4711.tableside.library-changed` (`LibraryChange.post()`,
  a `notify_post`, which the sandbox allows). Readers follow it with
  `LibraryChangeObserver`.
