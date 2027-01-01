# Scrollkeeper's architecture

Read from the code at commit `3985da7`. The details of each part are in the design documents:
[library-manager](docs/specs/library-manager/design.md) and [app-handoff](docs/specs/app-handoff/design.md).

## In short

Scrollkeeper lists, sorts and downloads the PDFs a person has bought from Paizo and DriveThruRPG. It is one Swift
package with a thin entry point for the Mac and another for the iPad and iPhone. One object, `LibraryStore`, holds the
state the views show, and reaches each store through a `LibraryProvider`. The library is a handful of JSON files on
the device, with no database and no iCloud. Other Tableside Toolkit apps read its list and its downloads from a shared
folder, and ask for a title with a link.

## Components

What Scrollkeeper exchanges with the world around it. An arrow means "gives data to".

```mermaid
flowchart TB
    paizo["Paizo"]
    dtrpg["DriveThruRPG"]
    keeper["Scrollkeeper"]
    shared[("Shared folder")]
    keychain[("Keychain")]
    data[("Data folder")]
    others["Other toolkit apps"]
    paizo <--> keeper
    dtrpg <--> keeper
    keeper <--> others
    keeper --> shared
    keeper <--> keychain
    keeper <--> data
    shared --> others
```

| Module | What it is |
| --- | --- |
| Entry points | one small file each, for the Mac and for iPad and iPhone. Both start the same app |
| `ScrollkeeperUI` | the windows and views |
| `ScrollkeeperKit` | the library: accounts, stores, titles, downloads |
| `ScrollkeeperFiles` | what happens to files on disk |
| `TablesideShared`, from [tabletop-kit](https://github.com/scooper4711/tabletop-kit) | the shared folder, the format of the library list, settings storage |
| `TablesideAccounts`, from tabletop-kit | credentials, and `KeptPassword`, which decides when a password may be sent |
| `AppNotices`, from tabletop-kit | About and the licenses |
| `ZIPFoundation` | unpacking archives |

| Scrollkeeper gives | To |
| --- | --- |
| the library list, `library.json`, with covers and downloads beside it | Mapsmith, Pluck, Pawn Shop, Field Guide, Turnkeeper |
| a list of titles handed over as a file, on the Mac only | Pluck, Field Guide |
| a title's files, opened in the app that asked, on the Mac only | Mapsmith, Pluck, Field Guide |

It takes links from Mapsmith, Pluck and Field Guide. How the apps work together is described in tabletop-kit:
[the shared folder][folder], [the links][links] and [the title list][title-list].

[folder]: https://github.com/scooper4711/tabletop-kit/blob/main/COOPERATION.md#scrollkeepers-shared-folder
[links]: https://github.com/scooper4711/tabletop-kit/blob/main/COOPERATION.md#scrollkeepers-links
[title-list]: https://github.com/scooper4711/tabletop-kit/blob/main/COOPERATION.md#the-title-list-file

## Dependency graph

Which module depends on which. An arrow means "depends on".

```mermaid
flowchart TB
    ScrollkeeperFiles --> ZIPFoundation
    ScrollkeeperKit --> ScrollkeeperFiles
    ScrollkeeperKit --> TablesideShared
    ScrollkeeperKit --> TablesideAccounts
    ScrollkeeperUI --> ScrollkeeperFiles
    ScrollkeeperUI --> ScrollkeeperKit
    ScrollkeeperUI --> TablesideShared
    ScrollkeeperUI --> TablesideAccounts
    ScrollkeeperUI --> AppNotices
    Scrollkeeper --> ScrollkeeperUI
```

These lines are the output of this command, without those of the test target, which depends on everything but
`Scrollkeeper`:

```sh
swift package dump-package |
  jq -r '.targets[] | .name as $from | .dependencies[] | "\($from) --> \((.byName // .product)[0])"'
```

`Scrollkeeper` is the Mac app. The iPad and iPhone app isn't in `Package.swift`: it is `ios/Scrollkeeper.xcodeproj`,
which links `ScrollkeeperUI` and has the UI tests.

### Inside ScrollkeeperKit

`ScrollkeeperKit` is one module, so the compiler doesn't check who uses whom inside it. Its folders form six groups,
one above the other, each a subsystem described below. An arrow means "uses"; a group may also use the ones further
down.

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

A subsystem isn't always a module: six of the eight are in `ScrollkeeperKit`, and Sharing has parts in two.

| Subsystem | Module | Responsible for | Not responsible for |
| --- | --- | --- | --- |
| Screens | `ScrollkeeperUI` | windows, menus, opening files | any decision about the library |
| Library | `ScrollkeeperKit` | what is shown; accounts, syncs, downloads, tags, choices, search and filters | how a store answers, how a title is sorted |
| Stores | `ScrollkeeperKit` | signing in, listing, download links, product details | keeping the list, deciding when to ask |
| Titles | `ScrollkeeperKit` | what a title is; grouping and sorting | network, files |
| Storage | `ScrollkeeperKit` | the JSON files; where a download belongs | deciding what to save |
| Files | `ScrollkeeperFiles` | archives, covers, Finder tags, the Trash, whose list is there | titles and stores: it knows neither |
| Sharing | `ScrollkeeperKit`: the lists, what a link says. `ScrollkeeperUI`: taking links and answering them | what other apps get | downloading: it asks Library |
| Demo | `ScrollkeeperKit` | an invented library | anything real |

| Subsystem | Owns | Used by | Runs on |
| --- | --- | --- | --- |
| Screens | selection and layout | the system | main actor |
| Library | the catalog in memory, one sync for each store, the download queue | Screens, Sharing | main actor |
| Stores | sessions and tokens, DriveThruRPG's product details, MyMiniFactory's records | Library | an actor for each session, for Paizo's storefront, and for each of the two files |
| Titles | nothing | all but Files | anywhere: values only |
| Storage | the catalog, tags, choices and update checks on disk | Library, Sharing, Screens | an actor for the JSON files |
| Files | covers, and the records of earlier accounts | all but Demo | anywhere; unpacking off the main actor |
| Sharing | the lists for other apps | Library, Screens | main actor; writes run behind it |
| Demo | a temporary folder | Library | anywhere |

### Screens

- **`StartsAtFirstTitle`** takes the covers, the list and the columns to the first title after a search, a filter or a
  choice in the sidebar. It listens to the query, not to the titles, so a sync moves nothing.
- **`NewListWhenNeeded`** makes the Mac a new list when titles come back or the order changes, since AppKit is slow to
  move thousands of rows. Only there the chosen title is then shown; iPhone, iPad and the covers stay where they are.

### Library

`LibraryStore` is the one object the views watch. Its extensions are split by task but share one state. An arrow means
"asks".

```mermaid
flowchart TB
    screens["Screens"] --> store["LibraryStore"]
    store --> provider["LibraryProvider"]
    store --> repository["LibraryRepository"]
```

- **`LibraryEnvironment`** hands it the outside world: the HTTP client, the kept passwords, the folders, the settings
  and the clock. The tests and the demo hand in their own.
- **`LibrarySession`**, in Screens, holds the `LibraryStore` that is shown, and swaps it when the demo starts or ends.
- **Saves run one after another**, off the main actor, and each one writes the whole file. One that fails is made good
  by the next.

### Stores

Each store has a `LibraryProvider`, so `LibraryStore` treats them alike. What they can do differs:

| | Paizo | DriveThruRPG | MyMiniFactory |
| --- | --- | --- | --- |
| Signs in with | email and password | application key | nothing |
| Looks for new titles in | the newest pages | the whole list | its records |
| Says if a file has changed | for one file | in the list | no |
| Downloads at once | 5 | 2 | 1 |

How a library is listed. An arrow means "calls".

```mermaid
flowchart TB
    paizo["PaizoProvider"]
    psync["CatalogSynchronizer"]
    pclient["LibraryCatalogClient"]
    psession["PaizoSession"]
    dtrpg["DriveThruProvider"]
    dsync["DriveThruSynchronizer"]
    products["DriveThruProductCatalog"]
    dclient["DriveThruCatalogClient"]
    dsession["DriveThruSession"]
    password["KeptPassword"]
    paizo --> psync
    psync --> pclient
    pclient --> psession
    psession --> password
    dtrpg --> dsync
    dsync --> products
    dsync --> dclient
    products --> dclient
    dclient --> dsession
    dsession --> password
```

`DriveThruProductCatalog` keeps what it learns, since a book taken off sale can't be asked about again.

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

A pure function, `EntitlementGrouper`, turns what the stores list into what the user sees. An arrow means "becomes".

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

In these diagrams a solid arrow is a request or a step, and a dashed one an answer.

### Checking for new titles

Shown for Paizo. Each store has its own sync, and they run side by side.

```mermaid
sequenceDiagram
    participant Store as LibraryStore
    participant Provider as PaizoProvider
    participant Paizo
    participant Disk
    Note over Store: The user checks for new titles
    Store->>Provider: what is new since these?
    loop Until a page has nothing new
        Provider->>Paizo: the next page, newest first
        Paizo-->>Provider: editions
        Provider-->>Store: the new ones
        Store->>Store: group and sort them
        Store->>Disk: library.json, if it changed
    end
    Store->>Disk: catalog.json
```

- **Afterward, in the background**, it fetches missing product details and covers, and asks about changes to downloaded
  files, within a daily limit.
- **If the list was never read to its end**, the same button reads all of it. Only such a full sync drops titles that
  the store no longer lists.

### Downloading a title

```mermaid
sequenceDiagram
    participant Store as LibraryStore
    participant Provider as LibraryProvider
    participant Server as The store's server
    participant Disk
    Note over Store: The user chooses Download
    Store->>Store: wait for a turn
    Store->>Provider: where is this file?
    Provider->>Server: ask for a link
    Server-->>Provider: a link
    Provider-->>Store: a link
    Store->>Server: download
    Server-->>Disk: a partial file
    Store->>Disk: move or unpack it into place
    Store->>Disk: library.json
```

On the Mac an older copy goes to the Trash.

### A title another app asks for

On the Mac:

```mermaid
sequenceDiagram
    participant App as Other app
    participant Handler as HandoffCoordinator
    participant Store as LibraryStore
    App->>Handler: a scrollkeeper://open link
    Handler->>Store: the files of this title?
    opt Missing or out of date
        Store->>Store: download it
        Handler->>App: links that report the progress
    end
    Store-->>Handler: the files
    Handler->>App: opens them there
```

On the iPad and iPhone the link brings Scrollkeeper forward, which selects the title and downloads it. Nothing is sent
back: the other app finds the title in the shared list.

## Rules that hold it together

- **`ScrollkeeperFiles` imports none of our other modules**, and doesn't know what a title is.
- **`ScrollkeeperKit` never imports `ScrollkeeperUI` or SwiftUI.**
- **A view never talks to a store's server.** It asks `LibraryStore`.
- **A new store is a new `LibraryProvider`.**
- **A kept password or key goes out only through `KeptPassword`.**
- **Tags and choices that can't be read are never written over.**
- **File paths come from what the store lists**, never from product details that arrive later, so they stay the same. A
  file counts as downloaded when it is where `FileLocator` puts it; there is no other record.
- **Signing out keeps the list and the files.** The list goes when another account signs in. The files stay until the
  user removes them.

`Package.swift` enforces the first rule and half of the second, and a lint rule the one about passwords. The rest are
agreements.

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
| `maps.json` | data folder, `Shared` | Sharing | Mapsmith 1.1 and earlier |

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
    ScrollkeeperUI --> ScrollkeeperDemo
    ScrollkeeperUI --> ScrollkeeperKit
    ScrollkeeperUI --> ScrollkeeperTitles
    ScrollkeeperUI --> ScrollkeeperFiles
    ScrollkeeperDemo --> ScrollkeeperKit
    ScrollkeeperDemo --> ScrollkeeperTitles
    ScrollkeeperKit --> ScrollkeeperTitles
    ScrollkeeperKit --> ScrollkeeperFiles
    ScrollkeeperTitles --> ScrollkeeperFiles
```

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
- **Two things to settle on the way:** `maps.json`, which only Mapsmith 1.1 and earlier read, and what becomes of
  the parked MyMiniFactory code.
