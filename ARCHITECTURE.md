# Scrollkeeper's architecture

Read from the code at commit `3985da7`. The details of each part are in the design documents:
[library-manager](docs/specs/library-manager/design.md) and [app-handoff](docs/specs/app-handoff/design.md).

- [In short](#in-short)
- [Components](#components)
- [Dependency graph](#dependency-graph)
- [Subsystems](#subsystems)
- [How data moves](#how-data-moves)
- [Rules that hold it together](#rules-that-hold-it-together)
- [What is stored where](#what-is-stored-where)
- [Where it should go](#where-it-should-go)

## In short

Scrollkeeper lists, sorts and downloads the PDFs a person has bought from Paizo and DriveThruRPG. It is one Swift
package with a thin entry point for the Mac and another for the iPad and iPhone. One object, `LibraryStore`, holds the
state the views show, and reaches each store through a `LibraryProvider`. The library is a handful of JSON files on
the device, with no database and no iCloud. Other Tableside Toolkit apps read its list and its downloads from a shared
folder, and ask for a title with a link.

## Components

The app has four parts of its own. An arrow means "calls".

```mermaid
flowchart TB
    entry["Entry points: Mac, iOS"] --> ui["ScrollkeeperUI"]
    ui --> kit["ScrollkeeperKit"]
    kit --> files["ScrollkeeperFiles"]
```

| Part | What it is |
| --- | --- |
| Entry points | one small file each, for the Mac and for iPad and iPhone. They start the same app |
| `ScrollkeeperUI` | the windows and views |
| `ScrollkeeperKit` | the library: accounts, stores, titles, downloads |
| `ScrollkeeperFiles` | what happens to files on disk |

It talks to two stores over the internet. An arrow means "sends requests to".

```mermaid
flowchart TB
    kit["ScrollkeeperKit"] --> paizo["Paizo"]
    kit --> dtrpg["DriveThruRPG"]
```

On the device it keeps things in three places. An arrow means "writes to".

```mermaid
flowchart TB
    kit["ScrollkeeperKit"] --> data["Data folder"]
    kit --> shared["Shared folder"]
    kit --> keychain["Keychain"]
```

Other apps come in by two doors. An arrow means "uses".

```mermaid
flowchart TB
    others["Other toolkit apps"] --> shared["Shared folder"]
    others --> links["scrollkeeper:// links"]
```

| Scrollkeeper gives | To |
| --- | --- |
| the library list, `library.json`, with covers and downloads beside it | Mapsmith, Pluck, Pawn Shop, Field Guide, Turnkeeper |
| a list of titles handed over as a file, on the Mac only | Pluck, Field Guide |
| a title's files, opened in the app that asked, on the Mac only | Mapsmith, Pluck, Field Guide |

It takes links from Mapsmith, Pluck and Field Guide, and no data. How the apps work together
is described in tabletop-kit: [the shared folder][folder], [the links][links] and [the title list][title-list].

[folder]: https://github.com/scooper4711/tabletop-kit/blob/main/COOPERATION.md#scrollkeepers-shared-folder
[links]: https://github.com/scooper4711/tabletop-kit/blob/main/COOPERATION.md#scrollkeepers-links
[title-list]: https://github.com/scooper4711/tabletop-kit/blob/main/COOPERATION.md#the-title-list-file

## Dependency graph

Our own modules. An arrow means "imports".

```mermaid
flowchart TB
    mac["Scrollkeeper"] --> ui["ScrollkeeperUI"]
    ios["iOS app target"] --> ui
    ui --> kit["ScrollkeeperKit"]
    ui --> files["ScrollkeeperFiles"]
    kit --> files
```

What `ScrollkeeperUI` imports from outside:

```mermaid
flowchart TB
    ui["ScrollkeeperUI"] --> notices["AppNotices"]
    ui --> shared["TablesideShared"]
    ui --> accounts["TablesideAccounts"]
```

What the two below it import from outside:

```mermaid
flowchart TB
    kit["ScrollkeeperKit"] --> shared["TablesideShared"]
    kit --> accounts["TablesideAccounts"]
    files["ScrollkeeperFiles"] --> zip["ZIPFoundation"]
```

`TablesideShared`, `TablesideAccounts` and `AppNotices` are packages of
[tabletop-kit](https://github.com/scooper4711/tabletop-kit). The graphs come from the manifest, except for the iOS app
target, which is in the Xcode project:

```sh
swift package dump-package | jq -r '.targets[] | .name as $t | .dependencies[]
  | (.byName // .product // .target)[0] as $d | "\($t) -> \($d)"'
```

### Inside ScrollkeeperKit

`ScrollkeeperKit` is one module, so the compiler doesn't check who uses whom inside it. Its folders form six groups,
one above the other. An arrow means "uses". Each group may also use the ones further down.

```mermaid
flowchart TB
    demo["Demo"] --> library["Library"]
    library --> sharing["Sharing"]
    sharing --> storage["Storage"]
    storage --> stores["Stores"]
    stores --> titles["Titles"]
```

| Group | Folders |
| --- | --- |
| Demo | `Demo` |
| Library | `Store` |
| Sharing | `Sharing` |
| Storage | `Storage` |
| Stores | `Networking`, `DriveThruRPG`, `MyMiniFactory`, `Sync` |
| Titles | `Models`, `Classification`, `Parsing` |

**In five places the code goes back up** (found by searching each folder for the types the others declare):

| From | To | Why |
| --- | --- | --- |
| Library | Demo | `LibraryEnvironment.demo()` builds the demo library |
| Sharing | Library | the code that writes the lists is an extension of `LibraryStore` and `LibraryEnvironment` |
| Storage | Library | `ChosenDownloadFolder` reads `SettingsStore` |
| Stores | Library | `PaizoProvider` takes the download limit from `LibraryStore` and makes a `SettingsStore`; `LibraryCatalogClient` knows `BuiltInTitles` |
| Titles | Stores | the classifier and `LibrarySource` ask which store a title key is from; `Entitlement` takes a `FileStatus` |

## Subsystems

An overview first; the parts with something to show have a diagram below.

| Subsystem | Responsible for | Not responsible for | Runs on |
| --- | --- | --- | --- |
| Screens | windows, menus, opening files, taking links | any decision about the library | main actor |
| Library | what is shown; accounts, syncs, downloads, tags, choices, search and filters | how a store answers, how a title is sorted | main actor |
| Stores | signing in, listing, download links, product details | keeping the list, deciding when to ask | an actor for each session |
| Titles | what a title is; grouping and sorting | network, files | anywhere: values only |
| Storage | the JSON files; where a download belongs | deciding what to save | an actor for the files' reads and writes |
| Files | archives, covers, Finder tags, the Trash, whose list is there | titles and stores: it knows neither | anywhere |
| Sharing | the lists for other apps, reading their links | downloading: it asks Library | main actor; writes run behind it |
| Demo | an invented library | anything real | anywhere |

| Subsystem | Owns | Called by |
| --- | --- | --- |
| Screens | selection and layout | the system |
| Library | the catalog in memory, one sync for each store, the download queue | Screens |
| Stores | sessions and tokens, DriveThruRPG's product details, MyMiniFactory's records | Library |
| Titles | nothing | Library, Stores |
| Storage | the catalog, tags, choices and update checks on disk | Library, Sharing |
| Files | covers, and the records of earlier accounts | Library, Storage, Screens |
| Sharing | the list for other apps | Library, Screens |
| Demo | a temporary folder | Library |

### Library

`LibraryStore` is the one object the views watch. Its extensions are split by task but share one state. An arrow means
"asks".

```mermaid
flowchart TB
    screens["Screens"] --> store["LibraryStore"]
    store --> provider["LibraryProvider"]
    store --> grouper["EntitlementGrouper"]
    store --> repository["LibraryRepository"]
```

- **`LibraryEnvironment`** hands it the outside world: the HTTP client, the kept passwords, the folders, the settings
  and the clock. The tests and the demo hand in their own.
- **`LibrarySession`**, in Screens, holds the `LibraryStore` that is shown, and swaps it when the demo starts or ends.
- **Saves run one after another**, off the main actor, and each one writes the whole file. One that fails is made good
  by the next.

### Stores

Each store has a provider, so `LibraryStore` treats them alike. An arrow means "is one of".

```mermaid
flowchart TB
    paizo["PaizoProvider"] --> provider["LibraryProvider"]
    dtrpg["DriveThruProvider"] --> provider
    mmf["MyMiniFactoryProvider"] --> provider
```

They can do different things:

| | Paizo | DriveThruRPG | MyMiniFactory |
| --- | --- | --- | --- |
| Signs in with | email and password | application key | nothing |
| Looks for new titles in | the newest pages | the whole list | its records |
| Says if a file has changed | for one file | in the list | no |
| Downloads at once | 5 | 2 | 1 |

**Paizo.** An arrow means "calls".

```mermaid
flowchart TB
    provider["PaizoProvider"] --> sync["CatalogSynchronizer"]
    sync --> client["LibraryCatalogClient"]
    client --> session["PaizoSession"]
    session --> password["KeptPassword"]
```

**DriveThruRPG.** An arrow means "calls". The product catalog keeps what it learns, since a book taken off sale can't
be asked about again.

```mermaid
flowchart TB
    provider["DriveThruProvider"] --> sync["DriveThruSynchronizer"]
    sync --> client["DriveThruCatalogClient"]
    sync --> products["DriveThruProductCatalog"]
    products --> client
    client --> session["DriveThruSession"]
    session --> password["KeptPassword"]
```

**MyMiniFactory is parked.** Its provider answers from records on the device and makes no requests. The code that files
a download for it has no caller in the app today, and Accounts doesn't offer it.

**Product details and covers** come from Paizo's storefront, whichever store sold the book, and from the store itself
when Paizo doesn't know the title. An arrow means "calls".

```mermaid
flowchart TB
    store["LibraryStore"] --> metadata["MetadataSynchronizer"]
    metadata --> storefront["StorefrontClient"]
    metadata --> provider["LibraryProvider"]
```

### Titles

A pure function turns what the stores list into what the user sees. An arrow means "becomes".

```mermaid
flowchart TB
    entitlement["Editions and details"] --> grouped["Editions grouped by key"]
    grouped --> sorted["Type, game, series, level"]
    sorted --> title["LibraryTitle"]
```

The user's own choice of type or game is laid over the automatic one and never replaces it.

### Demo

An invented library, answered by `DemoHTTPClient` from inside the app. Everything above the HTTP client is the real
code, which is why the UI tests run on it.

## How data moves

### Checking for new titles

Shown for Paizo. Each store has its own sync, and they run side by side.

```mermaid
sequenceDiagram
    participant L as LibraryStore
    participant P as Paizo
    participant D as Disk
    loop Until nothing is new
        L->>P: Next page
        P-->>L: Editions, newest first
        L->>L: Group and sort
        L->>D: library.json
    end
    L->>D: catalog.json
```

- **`library.json`** is written only when it changed.
- **Afterward, in the background**, it fetches missing product details and covers, and asks about changes to downloaded
  files, within a daily limit.
- **If the list was never read to its end**, the same button reads all of it. Only such a full sync drops titles that
  the store no longer lists.

### Downloading a title

```mermaid
sequenceDiagram
    participant L as LibraryStore
    participant S as Store
    participant D as Disk
    L->>L: Wait for a turn
    L->>S: Ask for a link
    S-->>L: Link
    L->>S: Download
    S-->>D: Partial file
    L->>D: Move or unpack it
    L->>D: library.json
```

On the Mac an older copy goes to the Trash.

### A title another app asks for

This is the Mac.

```mermaid
sequenceDiagram
    participant A as Other app
    participant H as Link handler
    participant L as LibraryStore
    A->>H: scrollkeeper://open
    H->>L: Files for this title?
    opt Missing or outdated
        L->>L: Download
        H-->>A: Progress
    end
    L-->>H: Files
    H->>A: Opens them there
```

On the iPad and iPhone the link brings Scrollkeeper forward, which selects the title and downloads it. Nothing is sent
back: the other app finds the title in the shared list.

## Rules that hold it together

- **`ScrollkeeperFiles` imports none of our other modules**, and doesn't know what a title is.
- **`ScrollkeeperKit` never imports `ScrollkeeperUI` or SwiftUI.**
- **A view never talks to a store's server.** It asks `LibraryStore`.
- **A new store is a new `LibraryProvider`.**
- **A kept password or key goes out only through `KeptPassword`.** A lint rule keeps every other way to the Keychain
  out.
- **Tags and choices that can't be read are never written over.**
- **File paths come from what the store lists**, never from product details that arrive later, so they stay the same. A
  file counts as downloaded when it is where `FileLocator` puts it; there is no other record.
- **Signing out keeps the list and the files.** The list goes when another account signs in. The files stay until the
  user removes them.

## What is stored where

**In the data folder**, for Scrollkeeper alone:

| File | What | Owner | Can a store give it back? |
| --- | --- | --- | --- |
| `catalog.json` | what the stores list | Storage | yes |
| `metadata.json` | product details | Storage | yes, unless no longer sold |
| `updatechecks.json` | when files were last checked | Storage | not needed |
| `userdata.json` | tags | Storage | **no** |
| `choices.json` | the user's types and games | Storage | **no** |
| `dtrpgproducts.json` | DriveThruRPG's product details | Stores | yes, unless no longer sold |
| `myminifactory.json` | MyMiniFactory's records | Stores | **no** |
| `libraryOwners.json` | whose list it is, not in backups | Files | not needed |
| `formerDownloads.json` | earlier accounts' files, not in backups | Files | no |

Scrollkeeper for Android has the last two in the same format. An older version of the app may open any of these files
after a newer one, so a new field needs a default.

**For other apps:**

| Thing | Where | Owner | Who reads it |
| --- | --- | --- | --- |
| `library.json` | shared folder | Sharing | the five apps above |
| `Covers` | shared folder | Files | Mapsmith, Pluck |
| `Files`, the downloads | shared folder, or one the user chose on the Mac | Library | the five apps above |
| title lists | data folder, `Shared` | Sharing | Pluck, Field Guide |
| `maps.json` | data folder, `Shared` | Sharing | nobody today; written for Mapsmith 1.1 and earlier |

**Elsewhere:**

| Thing | Where | Owner |
| --- | --- | --- |
| passwords and keys | Keychain | Library, through `KeptPassword` |
| download folder, whether each list is complete, refused sign-ins | settings | Library |
| tags, a second time | Finder tags on the downloads, Mac only | Files |

## Where it should go

A proposal, without a date.

`ScrollkeeperKit` is over the suite's limit of 5,000 lines of code for one module, at about 6,300. The six groups in it
are sound, but nothing enforces their order, and new sorting rules have no room. Two groups can leave without touching
a sign-in, a download or a stored format. An arrow means "imports".

```mermaid
flowchart TB
    demo["ScrollkeeperDemo"] --> kit["ScrollkeeperKit"]
    kit --> titles["ScrollkeeperTitles"]
    titles --> files["ScrollkeeperFiles"]
```

`ScrollkeeperUI` stays on top and imports all four.

| Step | What moves | Why | `ScrollkeeperKit` after it |
| --- | --- | --- | --- |
| 1 | Demo, to `ScrollkeeperDemo` ([#170](https://github.com/scooper4711/scrollkeeper/issues/170)) | nothing in the real library needs it | about 5,870 |
| 2 | Titles, to `ScrollkeeperTitles` | sorting rules get room to grow | about 4,680 |
| 3 | search and filters, to `ScrollkeeperTitles` | they are about titles only | about 4,550 |

Before step 2, the way back up from Titles to Stores has to go: `LibrarySource` then says which store a key is from, and
`FileStatus` moves down with the titles. After it, the compiler refuses a new one.

- **Stores stay in `ScrollkeeperKit` for now.** They are the next to leave if it fills up again. That move takes every
  sign-in with it, so it needs a reason of its own.
- **`LibraryStore` stays one object.** Its parts share one state, and splitting it would change how the app behaves.
- **Two things to settle on the way:** `maps.json`, which no app reads anymore, and what becomes of the parked
  MyMiniFactory code.
