# Scrollkeeper — Design

## Overview

A Swift package with four targets, plus an Xcode project for the iPad app:

| Target | Kind | Contents |
|---|---|---|
| `ScrollkeeperFiles` | library | Files on disk: what happens to old downloads (`DownloadRemoval`), whose list is there and what earlier accounts left (`LibraryOwners`, `FormerDownloads`), archives, covers and file names. Knows nothing about the library. Fully unit tested. |
| `ScrollkeeperKit` | library | Models, Paizo clients, sync, classification, persistence, downloads, the observable `LibraryStore`. Fully unit tested. Builds for macOS and iPadOS. |
| `ScrollkeeperUI` | library | SwiftUI views and the `App` itself. They render `LibraryStore` state and forward user actions to it. Builds for macOS and iPadOS; the few differences are behind `#if os(...)`. |
| `Scrollkeeper` | executable | The macOS entry point: one file that starts the shared `App`. |

`scripts/build-app.sh` wraps the macOS executable in a `.app` bundle and signs
it with `Resources/Scrollkeeper.entitlements`, which turn on the App Sandbox
(see the app-handoff design, Sandboxing).
`ios/Scrollkeeper.xcodeproj` builds the iPad app from the same package: its only
source file starts the shared `App`.

`scripts/sign-app.sh` signs the app with the first Developer ID Application
certificate in the keychain, with the hardened runtime and a secure timestamp,
or ad hoc when there is none (`SIGNING_IDENTITY` overrides it). On GitHub,
`scripts/add-signing-certificate.sh` puts the certificate from the
`DEVELOPER_ID_CERTIFICATE` and `DEVELOPER_ID_CERTIFICATE_PASSWORD` secrets into
a temporary keychain; without it a release fails and a trial build is signed ad
hoc. For a release, `scripts/notarize.sh` signs the disk image, has Apple's
notary service check it (the `NOTARY_APPLE_ID`, `NOTARY_TEAM_ID` and
`NOTARY_PASSWORD` secrets, or a notarytool keychain profile on a Mac) and
staples the ticket to it. The team ID is kept only in the secrets and the
keychain.

The package depends on ZIPFoundation for unpacking archives, because iPadOS has
no command-line tools to call.

### Platform differences

| | Mac | iPad |
|---|---|---|
| Downloads folder | `~/Library/Group Containers/<team ID>.io.github.scooper4711.tableside/Scrollkeeper/Files`, shared with the toolkit apps, changeable | the same folder in the iOS App Group (`group.io.github.scooper4711.tableside`), not changeable; the Files app doesn't show it |
| Open | default application (`NSWorkspace`) | Quick Look preview in the app |
| Space | Quick Look panel (`quickLookPreview`) of `previewFiles(for:)` | the same, with a keyboard |
| Other applications | "Open With" menu | share sheet |
| Zips the app does not keep | save panel, downloaded straight to the chosen place | downloaded to a temporary folder, then the share sheet |
| File tags | Finder tags, both directions | none; tags live in the app |
| Settings | Settings window | sheet opened from the toolbar |

On the iPhone (`TARGETED_DEVICE_FAMILY` 1,2) the split view collapses to one
column at a time. `LibraryWindow` reads the horizontal size class itself, outside
the split view, because the columns are compact on the iPad too, and on a
compact window it builds `phoneToolbar` (filters, downloads, a menu with the
view, Check for New Titles and Settings), shows the list for the columns view,
and binds the inspector to `showsPhoneDetails`, a sheet open while a title is
chosen. The downloads popover keeps `.presentationCompactAdaptation(.popover)`.

On iOS neither `showsPhoneDetails` nor the iPad's `showInspector` is kept between
launches: no title is chosen at launch, so the pane would open empty, in portrait
over the library and the sign-in screen (#89). Only the Mac keeps `showInspector`
(`@AppStorage`), because its details are a column beside the library.

## How the Paizo library works

These facts were established by observing the web library. None of it is a
documented API, so every step is isolated behind a small client type.

### Sign-in (store.paizo.com, BigCommerce)

1. `GET /login.php` to obtain session cookies.
2. `POST /login.php?action=check_login` with form fields `login_email` and
   `login_pass`. Success redirects to `/account.php…`; failure returns to
   `/login.php`.
3. `GET /customer/current.jwt?app_client_id=<appId>` returns a JSON Web Token
   that identifies the customer to the library app. The app id is published in
   the HTML of `/library/`, with the library app's address. The address is taken
   only when it is `https` on `paizo.com` or a subdomain of it, without a user
   name or a port; otherwise the known one stays.

The token behaves in ways that shaped `PaizoSession`:

- It is valid for 15 minutes, and the store hands out the **same** token to
  every request, from every session of that customer, until it has expired.
  Only then is the next one issued. A token can therefore arrive with seconds
  left to live, and signing in again does not produce a newer one.
- The library app answers a request that carries an expired token with a
  server error (status 500 or 501), not with an authentication error.
- A store session can end without notice; a token request on an ended session
  is answered with 404, and signing in again restores it. What ends a session
  is not known. Using the web library in a browser alongside the app does not:
  signing in, browsing, refreshing and downloading in both, in turn, works.

`PaizoSession` therefore reads the expiry from the token itself, stops using a
token 45 seconds before it lapses, and when the store returns one that is about
to lapse it waits until it has and asks again. A token request that fails is
followed by a new sign-in, unless Paizo has refused the kept password before:
`obtainToken()` then throws `PaizoError.keptPasswordRefused` and asks for nothing.
The password goes out only through the kit's `KeptPassword`
(`LibraryEnvironment.password(of:)`, one per source for the app's run), which also counts the
sign-ins without an answer; the lint rule `one_keychain_store` keeps another way
to it out. Its `SignInRefusals` keeps the refusal (`paizoRefusedSignIn` in the
settings) until a sign-in or Sign Out. It is a plain `true`, since our Keychain
item has no date to compare. `LibraryStore.start()` shows it in the status bar,
and `noteUserRequest()` tells `KeptPassword` that the user asked for something (1.7).

### Catalog (app.paizo.com, Next.js)

- `GET /customer-library?token=<jwt>&page=<n>` renders one page of 50
  entitlements, newest first. The data is embedded in the page as React Server
  Component "flight" chunks: `self.__next_f.push([1,"…"])`. Concatenating the
  chunks gives newline-separated rows; the row whose value is an array with an
  `entitlements` property carries `entitlements`, `count` and `tokenExpired`.
- A page takes about 15 seconds to render regardless of load, and pages can be
  requested in parallel. The sync therefore fetches page 1 to learn the count
  and then fetches the remaining pages six at a time.
- `GET /api/library/entitlement/customer/<packageId>?token=<jwt>` returns one
  entitlement as `{data: {…}}` in under a second: its `DigitalPackage` carries
  `DateLastUpdated`, `File`, `Filepath` and the individual files of the
  package. An unknown id is answered with status 500. The app uses it to check
  for updated files (see "Checking for updated files"); it does not use the
  individual files, since an archive is downloaded whole and unpacked.
- `GET /api/library/entitlement/customer?token=<jwt>&page=<n>` returns the same
  50 entitlements as the page, as JSON, and takes as long. It ignores requests
  for a larger page. The app does not use it.

### Failure messages

`FailureMessage.text(for:)` turns an error into the sentence Settings and the
library show (requirement 1.6). A `PayloadError`, an unexpected answer or a
404/410 from Paizo counts as a site change; a `URLError` for no connection or
no answer, and a 5xx status, have their own wording. `PaizoSession` turns a 403
at the sign-in into `PaizoError.turnedAway`; a 403 elsewhere, such as a file link
that has lapsed, stays a plain status. Everything else keeps the
error's own description. The site-changed text says to try again first, then points to the App Store.

### Downloads

1. `POST /api/library/download` with JSON `{key, legacy, token, customer}`
   returns `{data: <ticket>}`.
   - New storage: `key` is the package's `File`, `legacy` is `"false"`.
   - Old storage (file path contains `com.paizo.downloads.raw/`): `key` is the
     percent-decoded path after that marker, `legacy` is `"true"`.
2. `GET /api/library/download/<ticket>?token=<jwt>` returns `{data: <url>}`, a
   signed S3 URL that is downloaded without further authentication.

The web library also records a "last downloaded" date on the account after a
download. The app does not, so that it never writes to the account.

### Storefront metadata (store.paizo.com GraphQL)

The storefront home page embeds an anonymous GraphQL token. With it,
`POST /graphql` answers product queries by SKU: name, description, default
image, brand, category breadcrumbs and custom fields. Queries are limited by a
complexity budget; ten products per request fits.

## How the DriveThruRPG library works

All requests go to `https://api.drivethrurpg.com/api/vBeta/` with `Accept: application/json` (without it the
answers are JSON:API documents) and the suite's user agent.

1. **Sign-in** (`DriveThruSession`): `POST auth_key?applicationKey=<key>` returns a JWT good for six hours. It is
   reused until two minutes before it expires; a 401 renews it once. The kept key goes out through
   `KeptPassword` too, and only 496, the answer to an unknown key noted when this was written, is kept as a refusal
   (`driveThruRPGRefusedSignIn` in the settings). We know of no DriveThruRPG document about it, nor what else it may
   answer: 401 is shown as a wrong key, but counts as no answer.
   A try doesn't count as sent (`PasswordNotSent`) when the device was offline or couldn't reach the server, and the
   address that failed is the one the key was meant for. `URLSession` follows redirects by itself, and when a later
   address fails, the first server has the key: that counts.
2. **Listing** (`DriveThruCatalogClient.fetchPage`): `GET order_products?page=<n>&pageSize=50`, oldest first, with
   no total; a short page is the last. Each item has its files (one entitlement per pdf, epub or zip), a cover, a
   short description and the store's filters. An item without its identifiers counts as unreadable.
3. **Products** (`DriveThruProductCatalog`): `GET products/<id>` (public) gives the SKU, authors and page count. It
   is asked once per product and kept in `dtrpgproducts.json` (versioned: an older file marks its products for a
   new lookup). 403, 404 and 410 mean off sale: a kept entry stays, and a product never seen is described from the
   listing, kept only once a lookup has succeeded since launch. A failure isn't kept and is asked again at the
   next sync; a busy answer pauses lookups for ten minutes. Before the first raise of the file's version, keep
   the version per product and have the store ask again for refreshed keys (Maud, #136).
4. **SKU** (`DriveThruSKUResolver`): Paizo's SKU when given; for Paizo's publisher without one, a storefront name
   search (`searchProducts`), accepted only for an E SKU whose comparable name matches.
5. **Mapping** (`DriveThruMapping`): the title key is the SKU or `dtrpg-<product id>`; the brand comes from a
   Paizo category or the rule system filter; the product type filter feeds the classifier's category rules.
   For a `dtrpg-` title, `GameSystemRules.driveThruGame` takes a Pathfinder or Starfinder rule system with an
   edition first, then the first rule system of another game (`GameSystem.named`), then the SKU and title rules; a
   plain Pathfinder or Starfinder rule system gets its edition from the title. A Paizo title's brand never becomes a
   game.
   `EntitlementGrouper` names a merged title from its Paizo editions only.
6. **Download**: `POST order_products/<id>/prepare?index=<n>`, then `GET .../check` every two seconds until the
   watermarked file is ready, then a plain download of the URL it gives. Retries honor `Retry-After` up to two
   minutes.

In the store, `LibrarySource.driveThruRPG` has its own provider, account, credentials and sync; the views read
`hasAnyAccount`, `showsSourceFilter`, `visibleSyncs` and `isSyncing`. `LibraryQuery.sources` and
`LibraryScope.source` filter by store, `LibraryTitle.sources` says where a title comes from, and `FileLocator`
compares a Paizo edition's name only with Paizo's, so a DriveThruRPG copy never renames a Paizo file.

## How the MyMiniFactory library works

Scrollkeeper makes no request to MyMiniFactory (requirement 18.1); the web view does, as the user's browser.

1. **Account**: `LibrarySource.myMiniFactory` (Keychain server `www.myminifactory.com`). Adding it stores
   `Credentials.browserSignIn`, a marker with no secret; the browser keeps its own sign-in.
2. **Filing** (`LibraryStore.fileMyMiniFactoryDownload`): `PDFArchive` (in ScrollkeeperFiles) lists the PDFs of the file (none: removed,
   `MyMiniFactoryError.noPDFs`). The download is recorded (`MyMiniFactoryRecords`, `myminifactory.json`), its
   entitlement added, and `ArchiveExtractor.pdfsOnly` unpacks the PDFs into the edition's folder, which
   `FileLocator` names "<name> (MyMiniFactory)". Filing waits for a MyMiniFactory sync that read the records before
   the download was added, since that sync's end drops what it didn't list.
3. **Mapping** (`MyMiniFactoryMapping`): the download address `/download/<object>?archive_id=<archive>`
   (`MyMiniFactoryLink`) gives the package `mmf-<object>-<archive>` and the title key `mmf-<object>`, unless the
   file name starts with a Paizo SKU, which becomes the title key with its E. Without an address the file name
   makes both (`mmf-file-<words>`). The metadata of an `mmf-` title is its name;
   `LibrarySource.isStoreOnlyKey` keeps such keys away from Paizo's storefront.
4. **Sync** (`MyMiniFactoryProvider`): a full sync lists the records, so a removed record's edition goes. A
   records file that is there but doesn't decode throws `recordsUnreadable` (a missing one is empty), so the sync
   fails without dropping anything and `add` writes nothing; fields added later must decode with a default;
   `downloadURL` throws `downloadsInBrowser`; at most one download at a time.

## Components

```
Views ──► LibraryStore ──► LibraryProvider (one per LibrarySource)
              │              └─ PaizoProvider ──► CatalogSynchronizer ──► LibraryCatalogClient ─┐
              │                                                                                 ├─► PaizoSession ─► HTTPClient
              ├──► MetadataSynchronizer ──► StorefrontClient ───────────────────────────────────┘
              ├──► FileLocator, ArchiveExtractor, FinderTagger
              ├──► LibraryRepository (JSON files)
              ├──► CredentialStore (Keychain)
              └──► LibraryQuery, EntitlementGrouper, Classifier (pure)
```

### Networking

- `HTTPClient` — protocol with `send(_:)` and `download(_:to:progress:)`.
  `URLSessionHTTPClient` is the production implementation; tests use a stub.
  Its user agent is only `Scrollkeeper/<CFBundleShortVersionString>
  (Tableside Toolkit; +https://www.tablesidetoolkit.com)`, the suite's form, on
  every request to Paizo and DriveThruRPG alike (requirement 9.4).
- `PaizoSession` — actor. Signs in and hands out customer tokens, reusing one
  until shortly before the expiry it carries. Every sign-in drops the cached
  token, before and after, and a token that was on its way during a sign-in is
  asked for again (a generation count), so a token is always the last
  customer's. `forget()` drops the token and the paizo.com cookies
  (`HTTPClient.removeCookies(for:)`); `PaizoProvider.endSession()` calls it.
- `FlightPayloadParser` — extracts the `LibraryPage` from library page HTML.
  It scans for the chunk string literals rather than matching them with a
  regular expression: a single chunk can be several hundred kilobytes, which
  the regular expression engine gives up on without reporting an error.
- `LibraryCatalogClient` — pages and download URL signing.
- `LibraryProvider` — what the store needs from one store's library: sign in,
  list it all, list what's new, a download URL, how many downloads it allows at
  once and whether it answers per-file update lookups. `LibrarySource` names the
  stores (`paizo`, `driveThruRPG`); `PaizoProvider` wraps `PaizoSession`,
  `CatalogSynchronizer` and `LibraryCatalogClient`. The store keeps each
  source's account (`accounts`), sync (`syncs`, one task each) and stored
  credentials (`LibraryEnvironment.credentials(for:)`) apart, and stamps every
  `Entitlement` and `RemoteFile` with its source. A full sync drops only what
  its own source no longer lists; downloads go to the edition's provider, within
  both the overall limit of five and the provider's own.
- `StorefrontClient` — anonymous token and batched product metadata.

### Catalog model

- `Entitlement` — decoded leniently from Paizo's JSON; unknown or missing
  fields never fail the page. Its `source` and `checksum` came later: a stored
  `catalog.json` without them loads as Paizo's, with no checksum.
- `EntitlementGrouper` — groups entitlements into `LibraryTitle`s by SKU. The
  SKU is `ProvidedByProductSku`, else the embedded product's SKU, else the
  package's first product SKU; the literal `undefined` counts as missing.
  It keeps the classifier's result as `automaticClassification` and applies
  the user's `ClassificationChoice` over it as `classification`, which is what
  everything else reads (requirement 7.7).
- `EditionKind` — parsed from the entitlement name, tolerant of the spelling
  variants found in the data ("File Per Chapter", "File per Chatper",
  "Singel File", "(Single-File)").
- `Classifier` — pure function of title, SKU and storefront metadata producing
  a `Classification`. `LevelRangeParser` reads level ranges from summaries.
  A "Printables" store category or title wins over the title rules, which would
  otherwise call the packs adventures. A Paizo ePub novel's SKU (`PZOTEB…`)
  makes it fiction before the title rules too, so "Hell's Pawns" isn't pawns.
- `TitleNormalizer.baseTitle` also drops a name given twice over, as Paizo
  does for some downloads.
- `PlaceholderNames` renames entitlements whose name is a placeholder ("Test",
  "Accidental duplicate package - disregard") although their file is the real
  book, before grouping, so both the edition label and the file name use the
  new name. A placeholder takes the name of a properly named edition of the same
  product with the same file type and number of files, with the start of its
  package ID added ("… Single File (1a2b3c4d)"), as `FileLocator` does for two
  editions of one name; not its update date, which changes with an update and
  would move the file's path. Such a placeholder is sometimes the newer upload. Otherwise it is named from the product name, as Paizo names
  editions ("<product> - Single File" for a PDF). A label that already names its
  edition kind doesn't repeat it.
  Only the two products where Stephen met such names are repaired (Starfinder
  Player Core, PZO22001E, and Lost Omens: Draconic Codex, PZO13007E;
  `PlaceholderNames.affectedSKUs`), so no other edition is renamed by a guess.
  At start, `PlaceholderFileRenames` moves a file downloaded under the
  placeholder name to the edition's new name in the same folder, unless a file
  is already there.
- The title and download folder name are derived from entitlement data only,
  never from storefront metadata, so that paths stay stable when metadata
  arrives later.

### Sync

`CatalogSynchronizer` runs one sync and reports `SyncEvent`s through a callback:

- **Full**: page 1, then all remaining pages with six concurrent requests.
- **Refresh**: pages in order, stopping at the first page that contains no
  unknown entitlement. Each `SyncPage` carries its page number, and the store
  keeps `SyncProgress.pagesChecked` and `newDownloads` for the status bar.
  Its first new entitlement clears the source's `hasCompletedFullSync(for:)`, and its end sets it again, so after one
  that was cut off, even by the system ending the app, the next sync or launch is a full one (requirement 2.10). An older version reads the same key and does a full sync at launch.
- Each page is tried twice. A token reported as expired is renewed once, and a
  download request that fails with a server error is repeated once with a
  renewed token.

`MetadataSynchronizer` fetches storefront metadata for a batch of ten SKUs and
downloads each cover into the cover cache. `LibraryStore` queues the SKUs that
have no metadata as each page arrives and works through the queue in the
background, so artwork fills in while the catalog is still loading.

### Persistence

`LibraryRepository` reads and writes JSON files in the data folder,
`~/Library/Application Support/Scrollkeeper/` inside the app's container
(`~/Library/Containers/io.github.scooper4711.Scrollkeeper/Data/` on the Mac):

| File | Contents |
|---|---|
| `catalog.json` | entitlements |
| `metadata.json` | storefront metadata by SKU |
| `userdata.json` | tags by title id |
| `choices.json` | the type and game system the user chose, by title id (`ClassificationChoice`, nil fields are automatic) |
| `updatechecks.json` | when each edition was last checked for an update |
| `libraryOwners.json` | whose account each store's list came from (`LibraryOwners`, in ScrollkeeperFiles); left out of backups |
| `formerDownloads.json` | what replaced accounts had downloaded (`FormerDownloads`, in ScrollkeeperFiles); left out of backups |
| `Covers/<sku>.jpg` | cover artwork, in the toolkit folder instead when the app is in the App Group (app-handoff design, Sandboxing) |

`userdata.json` and `choices.json` (`UserDataFile`) hold what no store can give back. `LibraryRepository.load`
notes the ones that are there but can't be read (`unreadableFiles`), and its saves then throw
`UnreadableFileError` (requirement 8.5). `LibraryStore.canChange` refuses the change before that, so nothing looks
stored that isn't, and `UnreadableFilesAlert` tells the user. `startOver` renames the file to
`userdata-unreadable-1.json` or the next free number. A file is unreadable as a whole, except for an unknown
product type, which `ClassificationChoice` keeps as text (8.6). Any other new field in a choice would be dropped by
an older version's save, so adding one is a format change.

`LibraryStore.signOut(from:)` (requirement 1.5) deletes the source's
credentials, stops its work and waits for it, so no late page lands
afterwards, ends its session (`LibraryProvider.endSession()`) and clears its
`hasCompletedFullSync(for:)` (Paizo's keeps the key `hasCompletedFullSync` it
had before there were other sources). No file is deleted.

**Whose list it is** (requirement 1.5a, #185). `libraryOwners.json` maps a
store key to an owner, the same in Scrollkeeper for Android:

```json
{"paizo": "46b06dcd1ce7d8bdf29ce2677575bd21fd7b3879416d5b810dcc78b77e932b02"}
```

The owner is the SHA-256 of the email address, trimmed, lowercase, as UTF-8, in
lowercase hex; the example is `player@example.com`. `""` is nobody and matches
no account. Only Paizo has an entry, and a file that can't be read counts as
missing. When Paizo has accepted an account, `signIn(to:with:)`

0. notes the downloads of the list's owner when that is someone else
   (`prepareChange`). When that fails, the sign-in is refused;
1. gives a list without an owner one (`markOwner`): the signed-in account, or
   `""` when signed out. When that fails, the sign-in is refused;
2. keeps the account. When that fails, nothing has changed;
3. if the owner is someone else, calls `replaceList(of:)`: stops the work,
   notes the downloads once more, for one that ended meanwhile, writes `""`, deletes the list, waits until it is off the disk, and writes
   the new owner. `""` comes only here, because a refused step 2 would
   otherwise cost the first account its list;
4. signs the working session in and starts the full sync.

`finishAccountChange()` does step 3 at launch when the signed-in account isn't
the owner, before the titles are built, and gives a released version's list its
owner. Signed out, or with a Keychain that can't be read, it does nothing. When
a step of `replaceList` fails, the owner isn't the new account, and `runSync`,
the one place every listing goes through, lists nothing until a later launch or
sign-in has finished the change (`isListOfItsAccount`).

DriveThruRPG has no owner. `signIn` clears its `hasCompletedFullSync` before it
keeps a key the user entered, so a listing that is cut off, or never
starts, runs in full at the next launch. `AccountComparison` holds its pages
back until one has a package that is already known; from then on they are added
as they come. Added at once, the first pages of another account's listing that
is cut off would be found in common by the next one. At the end of a listing
without one, `replaceList(of:with:)` notes the downloads and puts the held
pages in the place of the old titles. When they can't be noted, the old titles
stay, the status line says why, and the next listing tries again.
The product details (`dtrpgproducts.json`) stay with a new key, because people
make one for the account they have, and only that file still sorts a book taken
off sale (17.4). `forgetLibrary(keeping:)` drops them once a full listing has
shown another account, except for the products it lists, and with Remove
Library. An empty listing drops none: it may be a mistake of the store's. Two
accounts that own one same product count as one, and then the details stay.

**What an earlier account left** (requirement 1.5c). `formerDownloads.json`,
the same in Scrollkeeper for Android, has one entry for each replaced account:

```json
[{"source": "paizo", "owner": "46b0…2b02", "files": [{"path": "Sample Adventure/PDF.pdf", "size": 1234567}]}]
```

Paths are relative to the download folder, sizes in bytes, an archive's the
total of its visible files. A file is in one entry, the newest; DriveThruRPG's
owner is `""`. `offered` gives the files of signed-in stores whose list is
complete, left by another owner, still of that size, inside the folder, and not
overlapping a place the present library uses, compared as the disk does (case
and accents). `LibraryStore` looks at launch, after each complete sync and
after Sign Out, and again right before removing. Removal goes through
`DownloadRemoval`, so to the Trash on a Mac, and then takes the title's folder
with `rmdir`, which refuses one that isn't empty; a `.DS_Store` left alone in it
goes first.

The line below the titles is switched on whenever files of any earlier account
are noted, also those a later account chose to keep: the next one hasn't read
of them. Two DriveThruRPG accounts that own the same free product look like
one. Then the first one's titles go at the end of the listing, and its files
stay without being offered.

Downloads that were cut off or failed are dropped with the list, so that none
is tried again for a library that is gone.

`removeLibrary` (requirement 1.5d) signs out of each store, stops its
downloads, removes the files when chosen, notes those that stay under `""`, so
that nothing says whose they were, and then deletes the list, the product
details and the owners. The tags and choices go when chosen, with the
`-unreadable-` files set aside before.

Descriptions, covers and update checks go with the list only when no other
source has an account or titles in it; otherwise only the source's entitlements
and the descriptions they alone used go.

Titles are derived from these at load time, so improving the classifier never
needs a migration. Classifying a few thousand titles takes a few hundred
milliseconds, so rebuilds reuse every title whose entitlements, metadata and
tags are unchanged.

### Downloads

`LibraryStore` asks `LibraryCatalogClient` for a signed URL and downloads to
`<path>.download`. `FileLocator` decides the final path:

- a plain file goes to `<download folder>/<title>/<edition name>.<ext>`;
- a zip of documents (`Edition.isUnpackedArchive`) is unpacked by `ArchiveExtractor` (the system's
  `ditto`) into `<download folder>/<title>/<edition name>/` and the zip is
  removed. Its files are listed with extras (`FileLocator.isExtra`: maps,
  posters, handouts, pawns, tokens) last, and Open picks the one file that
  isn't an extra. The sort works out each name once, and asking whether a
  title is downloaded sorts nothing and stops at the first file, since every
  refresh of the list asks it about all titles. The folder only appears once
  unpacking has finished (`DownloadRemoval.replace`: the old one steps aside
  as "<name> (old)", the new one moves in, then the old one goes to the
  Trash, so a step that fails leaves both), and the
  upload identifiers Paizo prefixes to file names are stripped;
- a zip whose name marks it as an asset pack (`Edition.isSavedElsewhere`:
  community use, JPG or PNG sets, logos, icons, audio) is downloaded to a
  location the user picks in a save panel (`LibraryStore.export`) and is not
  tracked afterwards.

A download folder the user chose in Settings is kept by `ChosenDownloadFolder`
both as a path and as a security-scoped bookmark (5.4a). The bookmark comes
first: it reaches the folder from inside the App Sandbox and follows it when
moved. The path is the fallback when the bookmark no longer resolves, such as
for a disk that isn't connected, and the bookmark is then kept for when it is.
A folder chosen before bookmarks were kept has only its path, and gets a
bookmark the first time the store reads it, while the app runs outside the
sandbox.

Paizo's download API reads the members of the request body by position, so
the body is written with its members in the order the web library uses:
`key`, `legacy`, `token`, `customer`.

A file counts as downloaded when it exists at that path, so there is no
separate download database to fall out of step. For the same reason the time of
a download is the creation date of the file (or of an archive's folder); a
download is out of date when the entitlement's update date is later than that.

The web library offers a "last updated" sort order (`sort=updated-desc`), but
the pages it returns are not in order of the update date in the data, so it
cannot be used to find recently updated files. Checked again in October 2026:
of the first 100 entitlements in that order 15 had an update date, out of
order, while the library held 270 dated ones; ascending and descending gave
nearly the same page. The category and game filters do not help either: only
some updated files carry them.

### Free titles

`BuiltInTitles` declares each free title as a `BuiltInTitle`: an `Entitlement`
whose package ID starts with `builtin-` and whose `filePath` is the public URL,
and the `ProductMetadata` the store would otherwise supply. `LibraryEnvironment
.builtInTitles` holds the ones to add (`BuiltInTitles.all` in the app, none in
tests unless asked for), and `rebuildItems()` groups `snapshot.adding(_:)`, so
they never reach `catalog.json`, `merge` or full-sync pruning. `RemoteFile
.isPublic` makes `performDownload` fetch the public URL instead of a signed
one; `candidates(in:)` leaves them out of update checks, and `needsMetadata`
never asks the store about their SKUs. Their `coverURL` is the parent book's
storefront image (15.5), found once from the storefront's answer for its SKU
(`PZO13003E`, `PZO9303E`); `start()` calls `downloadMissingBuiltInCovers()`,
which fetches each missing one through `MetadataSynchronizer.downloadCover(for:)`
on `builtInCoverTask` and rebuilds the items, so `library.json` gets them too.

### Checking for updated files

Since the list cannot say what changed, the app asks about one edition at a
time (`LibraryCatalogClient.fetchFileStatus`), which costs Paizo about a
fifteenth of a library page. `UpdateCheckPolicy` decides what to ask and holds
every number as a named constant:

| Constant | Value | Meaning |
|---|---|---|
| `dailyLookups` | 50 | lookups allowed in any 24 hours |
| `concurrentLookups` | 2 | lookups in flight at once |
| `minimumInterval` | 1 day | an edition is not asked about more often |
| `recentInterval` / `olderInterval` | 7 / 30 days | how often an edition is due |
| `recentAge` | 1 year | what counts as a recent edition |
| `listingThreshold` | 900 | downloaded editions above which the list is cheaper |
| `listingInterval` | 30 days | time between full syncs made for this reason |
| `listingConcurrentPages` | 2 | pages at once in such a sync |

The policy is a pure function of the downloaded editions, the log and the
time. It ranks editions by how overdue they are relative to their own interval
(never checked first), so one rule gives every case: a small library is checked
daily, a larger one in rotation with recent editions about four times as often
as older ones. The threshold is where the two costs meet: 900 lookups of about
a second against 61 pages of about fifteen.

`UpdateCheckLog` (`updatechecks.json`) records when each edition was last
checked and when the library was last listed in full. The allowance is counted
from it: the lookups logged in the last 24 hours. A check on opening a title
is not held back by the allowance but counts toward it.

`FileStatusFetcher` runs the lookups and stops at the first failure, returning
what it learned. `LibraryStore+UpdateChecks` applies the results to the
entitlements (update date, file name and path), which makes the existing
out-of-date logic show the badge.

`LibraryStore.download` keeps the order downloads were asked for. Five run at a
time; the rest are `waiting` and start as running ones finish. `downloadJobs`
is what the downloads list shows.

The app uses an ordinary `URLSession`, not a background one, so iPadOS cuts its
downloads off when it suspends the app. Three things soften that:
`DownloadContinuity` asks for background time when the scene goes to the
background with downloads pending; `URLSessionHTTPClient` keeps the resume data
of a download that was cut off and continues from it on the next attempt for
the same destination, starting over if the server refuses; and
`LibraryStore.resumeInterruptedDownloads` restarts interrupted downloads when
the scene becomes active. A background `URLSession` would let long downloads
finish while the app is suspended, at the cost of delegate-based plumbing and
relaunch handling; it has not been needed so far.

`LibraryStore.quickActions(for:)` decides what the hover buttons and the
right-click menu offer for a title. It ranks the editions by
`Edition.downloadPreference` and looks at what is on disk.

Opening is done by the views with `NSWorkspace`: "Open" uses the default
application, "Open With" lists `urlsForApplications(toOpen:)`.

### Tags

`FinderTagger` reads and writes `URLResourceKey.tagNamesKey`. `LibraryStore`
writes a title's tags to its downloaded files whenever the tags change or a
download finishes, and merges tags found on files into the title at load.

### Credentials

`Credentials`, `CredentialStore` and `InMemoryCredentialStore` come from the kit's
`TablesideAccounts`; Scrollkeeper keeps its own Keychain items: `SourceKeychainStore`
(not the kit's `KeychainCredentialStore`, which syncs through iCloud Keychain) stores one
internet-password item per source, under
the source's `keychainServer` (`store.paizo.com` for Paizo). An application
key (DriveThruRPG) is stored as the password of the fixed account name
`application-key` (`Credentials.applicationKey(_:)`). The app is not associated with the paizo.com domain, so it
cannot read the Passwords app's entry for the site directly; instead the
sign-in form's fields declare username and password content types, which lets the
user fill them with Password AutoFill.

The account views are the kit's (`AccountsSettingsTab`, `AccountsSheet`,
`AccountSection`, `AccountSignInForm`). `StoreAccount` (ScrollkeeperUI) is the
`AccountProvider` of each store: "Paizo Library" (email and password) and
"DriveThruRPG" (`.key`, "Application Key"); MyMiniFactory is left out while it
is parked. It signs in and out through `LibraryStore`:

- `signIn(to:with:)` asks the source's `LibraryProvider.checkSignIn(with:)`,
  which checks the account in a session of its own: Paizo on a new
  `URLSessionHTTPClient` (`LibraryEnvironment.makeCheckingHTTP`), without the
  working session's cookies; DriveThruRPG with a key exchange whose token
  isn't kept. Then `Task.checkCancellation()`, the account is kept, the
  working session signs in with it (`signIn(with:)`; a failure there is left
  to the next sync, which signs in from the kept account) and the first sync
  starts. A refusal throws `SignInFailure`, whose description is
  `FailureMessage`'s text, and changes nothing (Update Password…).
- `signOut(from:)` throws when the Keychain item can't be removed, and the
  account then stays.
- `accounts` holds the kit's `AccountState`: signed out, or signed in as an
  email (none for an application key).

### Views

- `LibraryWindow` — `NavigationSplitView`: sidebar of filters, content in the
  chosen view mode, detail pane.
- `FilterButton`, `FilterPanel` — the filters of `LibraryQuery`, which are sets kept in memory only; an empty set
  means any. A popover on the Mac and iPad, which shrinks on a low screen, and a sheet on the iPhone, also on
  its side, where the opened filter scrolls to the top, because a menu didn't stay open: on iOS 27.2
  `menuActionDismissBehavior(.disabled)` made no difference to a toolbar menu with submenus, though it works in
  Field Guide's filters sheet. `LibraryQuery.choiceLabel` words a row as Field Guide's filters do.
- `ActiveFiltersBar` — which filters are on (`LibraryQuery.activeFilters`), above the titles while any is.
- `CoverGridView`, `TitleListView`, `TitleTableView` — the three view modes.
- `SharedBeginnings` — the title beginnings five or more titles share (6.1a), worked out for all titles at once. It
  imports only Foundation. `TitleListView` keeps them in `LatestBeginnings`, which works them out again only when
  `LibraryStore.items` changes; a row gets its own title's two parts.
- `NewListWhenNeeded` — on the Mac, shows the list or the table, and makes a new one when `LibraryStore.listNumber`
  changes: the user's search, filters or sidebar brought titles in, or the order changed. The old one leaves
  the window before the new one is made, since moving its rows among thousands of others froze the app (#226). A new list
  scrolls to the chosen title; a new table starts at its top and keeps the column widths. Either
  gets the keyboard when the old one had it. When a query only takes titles out, the list stays and is scrolled to its
  first row (6.4c); a changed search starts at the top in a new list too.
- `TableBehind` — hands over the AppKit table in front of it, which SwiftUI gives no other way to. The Mac's table is
  told there that its rows are equally high (`useOneRowHeight`), so that it doesn't keep every row it has shown, which
  made a sort slow after a long scroll. The list isn't: its rows may differ in height.
- `TitleDetailView` — cover, summary, metadata, editions and their files, tags.
- `SyncStatusBar` — progress bars for catalog and artwork.
- `SettingsView` — credentials and download folder.

## Demo library

- **Catalog** (`DemoCatalog`): the invented titles, each edition naming the file it serves, plus the PDFs' own
  titles (pawn collections, token set, Battle Cards, Field Guide's two sample sourcebooks). `LibraryEnvironment.demo()`
  adds `BuiltInTitles.all`.
- **Settings** (13.1): `SettingsStore.inMemory()`, the kit's `InMemorySettingsStorage` instead of user defaults, so a demo
  launch writes no preferences file. The tests use it too; only `live()` uses `SettingsStore.standard`.
- **Files** (`Demo/Files`, a resource of `ScrollkeeperKit`): written by tabletop-kit's `DemoLibraryTool` from a
  checkout beside this one (the battle maps at Flip-Mat size, 24 by 30 inches), with the Community Use art from
  `../community-use-artwork`, plus Field Guide's two samples from `../field-guide/Resources/Review/` (Monster
  Core's has its ORC stat blocks beside Paizo blog art; both have placeholder lore); `make demo-pdfs` (`scripts/
  make-demo-pdfs.sh`) rewrites them, and they are committed, so CI and the iPad build need neither checkout.
- **Server** (`DemoHTTPClient`): a download ticket carries the requested file's name (`downloadKey`), its signed
  address is `https://files.demo.invalid/<file>`, and the download copies that bundled file, or a one-page PDF for
  a file it doesn't have (the ePubs). Addresses outside the demo (the free titles' `downloads.paizo.com`, and
  their covers' host, which `send` checks first) go to a real `HTTPClient`, which tests replace. Covers: each product's `defaultImage` is
  `https://covers.demo.invalid/<SKU>.jpg`, answered with `DemoCover`, the title's name on a band of color.
- **Sharing** (13.7, `DemoSharing`): on the Mac, `demo()` uses `ToolkitGroup.scrollkeeperFolder()` when it holds
  no `library.json`, or one the demo wrote, which `.demo-library` beside it marks. Downloads and covers then go to
  its `Files` and `Covers`, and `library.json` is written as for a real library. `live()` removes the demo's
  `Files`, `Covers`, `library.json` and mark before moving a real library in (`DemoSharing.removeDemo(from:)`).

- **From the sign-in screen** (13.8): `LibrarySession` (ScrollkeeperUI) owns the `LibraryStore` the app shows;
  the Mac's `AppDelegate` and the iPad's app hold one. `startDemo()` replaces the store with one on `demo()`;
  `leaveDemo()` calls the demo store's `endDemo()` (cancels its downloads, removes its temporary data folder) and
  replaces it with one on `live()`. Views, `LibraryCommands` and `HandoffCoordinator` read `session.store` when
  they need it, so they follow the switch. `EmptyLibraryView` says
  "Opening Your Library" until `LibraryStore.isLoaded` (#225), and offers **Try the Demo Library** while signed out;
  `DemoBanner` above the catalog shows while `isDemo`, with **Leave Demo**.
- **Accounts in the demo** (13.9): `StoreAccountSections` shows `LeaveDemoSection` in place of the accounts. The
  launch argument `-demoAccounts` keeps the demo's accounts on show, for the UI test that signs out.

- **DriveThruRPG** (`DemoDriveThru`, 17.9): `DemoHTTPClient` answers `api.drivethrurpg.com` from inside the app:
  a key sign-in, one listing page, product lookups with no SKU, and downloads prepared at once from the demo's
  files. Its Paizo copy is found by the storefront name search, which the demo's GraphQL answers too.

## Testing

`ios/UITests` holds XCUITest cases that drive the iPad app in a simulator. They
launch it in demo mode (`LibraryEnvironment.demo`, backed by `DemoHTTPClient`
and `DemoCatalog`), which goes through the same sign-in, sync and download code
as the real thing. They exist because some faults only show in the running app:
a toolbar button drawn with an overlay looked normal on iPadOS 26 but no longer
received its taps, which no unit test could have caught.

Unit tests use Swift Testing. Network types are tested against a stub
`HTTPClient` with fixtures modeled on real responses but containing no account
data. `URLSessionHTTPClient` is tested through a `URLProtocol` stub.
`scripts/coverage.sh` fails when line or region coverage of `ScrollkeeperKit` and `ScrollkeeperFiles`
is below 80%. Swift's coverage tooling does not report branch coverage; region
coverage is the closest measure and is used in its place.

SwiftUI view declarations are not unit tested and are not part of the measured
target.

## The Mac App Store build
`scripts/build-app.sh` reads `CHANNEL`. For `appstore` it adds `-Xswiftc -DAPP_STORE`; both Ko-fi links sit in
`#if !APP_STORE`. After signing, the script greps the binary for the donation page, then hands the bundle to
tabletop-kit's `package-appstore.sh` (Assets.car, profile, Apple Distribution signature, installer package). The
privacy manifest lives in `Resources/` for the Mac and `ios/App/` for the iPad; keep the two identical.
