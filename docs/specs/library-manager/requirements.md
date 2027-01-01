# Scrollkeeper — Requirements

Scrollkeeper is an unofficial library manager for a customer's Paizo purchases.
The name deliberately contains no Paizo trademark; Paizo is named only to say
what the app works with.

## Purpose

Scrollkeeper keeps a local copy of the customer's catalog and offers fast
browsing, searching, classification, tagging and downloading in a native app.
A customer with a few thousand titles can then find and open any of them at
once, online or off.

## Glossary

- **Entitlement**: one downloadable package the account owns, as listed by the
  Paizo library (for example "Pathfinder NPC Core PDF - File per Chapter").
- **Title**: one product. A title groups all entitlements that come from the
  same product SKU.
- **Edition**: one entitlement shown inside its title (single file, file per
  chapter, lite single file, ePub, and so on).
- **Archive**: an edition that Paizo delivers as a zip file, such as a
  file-per-chapter edition or a set of map images.
- **Sync**: fetching the list of entitlements from Paizo.

## 1. Credentials

1.1 The accounts use the Tableside Toolkit's shared account settings
    (tabletop-kit `TablesideAccounts`): on the Mac an Accounts tab in Settings
    (⌘,), on iPad and iPhone an Accounts sheet opened from "Accounts…" in the
    iPad's Settings menu or the iPhone's More menu. The Paizo store is the "Paizo Library Account", apart from
    paizo.com's Organized Play sign-in. Each account shows whether it is signed
    in, with Sign In…, Update Password… (Update Application Key…) and Sign Out…. The app
    never asks for a sign-in at launch.
1.2 The password is stored in the macOS Keychain, never in a plain file or in
    user defaults.
1.3 The email and password fields are marked as username and password fields so
    that Password AutoFill from the Passwords app can fill them.
1.4 Sign In… opens the shared sign-in form, which checks the credentials with
    Paizo before they are kept and stays open with the reason when Paizo
    refuses them. A new password is checked in a session of its own, so a
    session already signed in can't pass a wrong one, and a refused or canceled
    change leaves the account signed in as it was.
1.5 The user can sign out. Signing out, after a confirmation, removes the
    stored credentials and nothing else (#185): the library list, covers and
    descriptions stay, and so do tags, chosen types and game systems (7.7) and
    every downloaded file. The confirmation says so. It also ends the Paizo
    session: its token and cookies are dropped. While signed out, the titles
    show and downloaded files open, a line above them says which store is
    signed out, and nothing is asked of that store: no listing, update check,
    description or cover. A title that isn't on the device shows "Sign in to
    download" instead of a button; the free titles need no account.
1.5a The list goes only when another Paizo Library account has signed in,
    after Sign Out or in place of the kept one: another email, whatever its
    case and the spaces around it. Paizo has then accepted the account and it
    is kept; a refused sign-in changes nothing. A full sync lists the new
    account's titles. Downloaded files, tags and choices always stay. A change
    cut off halfway is finished at the next launch, before anything is shown
    or listed; until then no account ever sees or adds to another one's list.
    When the device can't replace the list, the status line says so.
1.5b The same account after Sign Out keeps its list, and a full sync runs
    behind it. A new password while signed in (Update Password…) starts none.
    A DriveThruRPG application key does not say whose account it is: a key
    the user enters starts a full sync, also the kept one entered again,
    which drops what it doesn't list when it has run to its end. When it then
    has no package in common with the titles before, it is another account.
    Until one is found, the titles before stay and nothing is added to them.
1.5c After another account's list has been loaded to its end, the app offers to
    remove the downloaded files the earlier account left and the library
    doesn't have, and says how many and how large they are. It says so once,
    below the titles; closing that keeps the files, and the offer stays under
    Accounts. Nothing is removed without a question that names the number and
    size and says that some may no longer be available from the store. Never
    offered: a file that changed since, one the library has or would put in
    the same place, a free title's, or one the app didn't download.
1.5d Remove Library from This Device, under Accounts, is for giving a device
    away. It signs out of every store and removes the list, covers and
    descriptions. Two boxes, off to begin with, add the tags with the chosen
    types and game systems, and the downloaded files the app knows of, with
    their number and size. The button names the files when they go too. On the
    Mac, tags stay in Finder on files that are kept, and the sheet says so; on
    iPad and iPhone it says that removed files are deleted for good, with any
    notes made in them, as the offer in 1.5c does. Files the app didn't
    download stay, and so does the download folder. The lists for
    the other Toolkit apps name no removed title. When something can't be
    removed, the app says so and it can be asked again. The demo doesn't have
    it.

1.6 Each way signing in or loading the library can fail has its own
    message, and none leaves a spinner running: a wrong password, no internet
    connection, Paizo's website not answering or being down, and Paizo's
    website having changed so that a page or answer can't be read. The last
    says to try again in a few minutes first, and only then that the website
    may have changed and to look for a newer version in the App Store.

1.7 Once Paizo has refused the kept password, the app does not send it again:
    not at a launch, a sync, an update check or a download, nor after a
    restart (#189). It says so, and only a sign-in under Accounts sends a
    password. A success or Sign Out ends this. No network, a timeout and an
    error status are not refusals, but Paizo may have refused the password
    without the app hearing of it: after two sign-ins without an answer in one
    run, the app sends it once more only when the user asks for something
    (Load Library, Reload Entire Library, Check for New Titles, a download,
    Retry or Resume). The status line leads to the accounts when only a
    sign-in helps.
1.7a Status 403 at the sign-in, as Paizo gives some VPNs, is no refusal: the
    message says that the connection was turned away, not the password, and the
    sync doesn't try again by itself (#221).
1.7b The same goes for a DriveThruRPG application key (#190). Only status 496
    is a refusal. 401, 403, a request to slow down, a server's fault and a
    timeout are not, so none of them locks out a good key. After two tries
    without an answer the status line says to try again, and only then names
    the key, since the site may just have been out of order. A try in which the
    key certainly never left the device, as when it is offline, doesn't count,
    so a later one still signs in by itself. Books already downloaded stay
    usable. A refusal is kept on this device only, as the
    password and the key are.

## 2. Catalog sync

2.1 When valid credentials exist and the library has never been fetched to the
    end, the app starts a full sync automatically. This also restarts a first
    sync that was interrupted.
2.2 A full sync downloads every entitlement of the account.
2.3 While a sync runs, the app shows a progress bar with the number of
    entitlements fetched and the total.
2.4 Titles appear in the window as soon as their page has been fetched; the
    user does not have to wait for the sync to finish.
2.5 The catalog is stored on disk and loaded at the next launch without
    contacting Paizo.
2.6 The user can ask for a refresh. A refresh fetches only the newest
    entitlements and stops when it reaches ones that are already known. Since
    it can't know how many pages that takes, it shows how many pages it has
    checked and how many new downloads it has found instead of a progress bar.
2.7 The user can ask for a full resync.
2.8 The user can cancel a running sync. What was already fetched is kept.
2.9 A failed page is retried; if it still fails, the sync reports the error and
    keeps what was fetched.
2.10 A refresh that ends early after finding new entitlements leaves older new
    ones unlisted. The next refresh, or the next launch, then does a full sync.

## 3. Artwork and summaries

3.1 For each title the app fetches a cover image and a summary from the public
    Paizo storefront, which needs no sign-in.
3.2 This runs concurrently with the catalog sync and has its own progress
    indication.
3.3 Other metadata the storefront offers is kept as well: game edition (brand),
    category path, page count, starting level, author, release date and the
    link to the store page. Paizo gives a release date for only a small share
    of products; the details show "Released" for those and omit it otherwise. The author is the storefront's author field when there is one, and
    otherwise the credit in the summary ("Written by …", or a "by …" line).
3.3a Metadata stored by a version of the app that kept fewer fields is fetched
    again; cover artwork is not downloaded again.
3.4 Artwork and metadata are cached on disk and not fetched again for titles
    that already have them.
3.5 A title that the storefront does not know is still shown. Its cover is the
    product image Paizo lists with the entitlement when there is one, and a
    placeholder otherwise.

## 4. Grouping

4.1 Entitlements that come from the same product SKU are shown as one title.
4.2 Each edition is labeled by its kind: Single File, File per Chapter, Lite
    Single File, Lite File per Chapter, ePub, or the distinguishing part of its
    name.
4.3 An entitlement without a usable SKU is shown as its own title.

## 5. Downloading

5.1 The user can download any edition of a title.
5.2 For documents a zip file is only the means of delivery. When an edition
    arrives as a zip (a file-per-chapter edition, a single-file edition
    bundled with its maps, a scenario with handouts), the app downloads the
    zip, unpacks it into a folder for that edition, removes the zip and keeps
    the unpacked files. The individual files are then listed under the edition.
5.2a A zip of material that is not for reading in the app is not kept by the
    app: community use packages, image sets (JPG, PNG), logos, icons and
    audio. Downloading one asks where to save the zip and saves it there.
5.3 Downloads show progress. At most five run at a time, to go easy on Paizo's
    servers; any more wait their turn.
5.3a A downloads list, opened from the toolbar, shows every download that is
    running, waiting or has failed. Each can be canceled or, once failed,
    retried or dismissed, and all pending ones can be canceled together. The
    list can be opened at any time, including while downloads are running.
5.3c A download cut off by a lost connection, or by the app being put to sleep
    when the user switches away on an iPad, is marked interrupted. It resumes
    by itself when the user returns to the app, continuing from where it
    stopped when the server allows, and can also be resumed by hand. On an
    iPad the app asks the system for extra time when it is sent to the
    background with downloads under way, so that short ones can finish.
5.3b There is deliberately no way to download everything, or several selected
    titles, in one step.
5.4 A downloaded file is kept on disk. Its location is a folder inside the
    user's Library directory by default and can be changed in Settings.
    Settings names the folder rather than showing its path: the default
    reads "Scrollkeeper", on this Mac, as the other Tableside Toolkit apps
    show it; the path is in the help tag.
5.4a A download folder the user chose is remembered so the app can still reach
     it when it runs in the App Sandbox, and is found again after the user
     moves or renames it. A folder on a disk that isn't connected stays
     chosen.
5.5 Once a file is downloaded, the app offers "Open", "Open With" and "Show in
    Finder" instead of "Download". "Open With" lists every application that
    has registered itself for the file's type.
5.6 The user can delete a downloaded file from within the app. Files the user
    put into an unpacked folder are not lost with it (#187):
    - On the Mac, a deleted download goes to the Trash, and the app says that
      its space is free once the Trash is emptied.
    - An update or a repeated download puts the old one in the Trash once the
      new one is in place, and says so when the old folder had files that the
      new one doesn't have.
    - Where a download can't go to the Trash, as on some network drives, it is
      deleted for good only when the user agrees. An update moves the files the
      new download doesn't have into the new folder; a file with the same name
      is replaced. If one can't move, the old folder stays beside the new one,
      and the app names it.
    - The question gives the reason: that the disk has no Trash only when it
      has none (#195).
    - A download that can't be deleted stays, and the app says why, also on an
      iPad and iPhone (#195).
    - The demo deletes for good: nothing in it is the user's.
    - On an iPad and iPhone it is deleted for good: the app's folder isn't
      shown in Files, and no other can be chosen.
5.7 An entitlement that has no file attached on Paizo's side is shown as
    unavailable.
5.8 Where Paizo's library gives the date a file was last updated, each edition
    shows it. A download made before that date is marked as out of date and
    offers "Update", which downloads the current file in its place.
5.9 Paizo gives an update date only for files it has changed since moving to
    its current library system, so most older files have none and are never
    marked. Update dates of files already in the catalog are refreshed by a
    full resync (2.7) and by the checks of section 14, not by a refresh (2.6):
    Paizo's library cannot be listed in order of last update.

## 6. Browsing

6.1 The app offers three views of the catalog: cover thumbnails, a list, and a
    column view (table).
6.1a When five or more different titles of the library share a beginning, such
    as "Pathfinder Flip-Mat Classics", the list shows it in small text on a line
    of its own above the rest of the title (#229). The beginning ends at the
    first colon or before the first number ("#163", or a scenario's "4-P1"
    without the number sign), whichever comes first. It
    is counted in the whole library, so a title looks the same during a search
    or with a filter set. A long title takes up to two lines, with or without a
    shared beginning, and all it needs at the accessibility text sizes. Sorting, the search and VoiceOver use the whole title.
6.2 The column view can be sorted by clicking a column header. The chosen sort
    order also applies to the other two views.
6.3 A search field filters titles as the user types. It matches the title, SKU,
    edition names, series, author, summary and tags. All words must match.
6.4 Titles can be filtered by game system, product type, format, level and tag,
    and by download state: downloaded, not downloaded, or update available. A title counts as
    downloaded when at least one of its files is on disk. "Not downloaded"
    combined with a category shows what in that category is still missing.
    Each filter takes several values: a title passes it with any one of them,
    and has to pass every filter that is set. Levels 1, 2 and 3 with Adventure
    Path finds adventure paths for level 1, 2 or 3. A title without a level is
    left out once a level is chosen. The filter button opens a panel (a sheet on
    the iPhone) that stays open while the user chooses: a row for each filter
    says what is chosen and opens to its values, with Any to clear just that
    one. While a filter is set, a line above the titles says which are on and
    offers to clear them, and VoiceOver hears how many on the filter button.
6.4a When the search and filters match nothing and a filter is set, the empty
    view offers to clear the filters and the filter button pulses briefly.
6.4c On the Mac, a search always shows its first match, wherever the list was scrolled to before and also when the
    chosen title is among the matches. A filter or a choice in the sidebar that only takes titles out starts at the
    first title too. One that brings titles in, and clearing a search or a filter, shows the chosen title in the list
    view. Titles that a sync adds don't scroll the list.
6.4b Holding the pointer over a title in the cover or list view shows quick
    actions, and a right-click (or a long press on the iPad) offers the same in
    every view:
    - Download, when the title has nothing on disk. It fetches one edition,
      the most common: the single file before the file per chapter, a PDF
      before an ePub, full quality before lite. Editions without a file and
      zips that ask where to be saved (5.2a) are never picked.
    - Update, when a copy on disk is out of date (5.8).
    - Open, when there is a copy on disk. It opens with the default
      application for the file. When an unpacked zip holds the book beside
      its maps, posters or handouts, the book opens, and is first in the
      iPad's preview; other sets of unpacked files open as their folder on
      the Mac and as a preview of all of them on the iPad.
6.5 Selecting a title shows its details: cover, summary, metadata, editions
    with their download actions, and tags.
6.5a On iPad and iPhone the details' small buttons (a download's menu, the tag
    menu, the pencil beside Game, the x on a tag) and the x in Downloads react
    to a finger within 44 by 44 points, as Apple asks, while the icons keep
    their size. Tags sit close together: there it is as high as fits.
    VoiceOver has a name for each (#205).
6.5b In the cover grid VoiceOver reads each cover as one button: the title and
    the line below it, whether it is selected, and what its badge means. The
    quick actions of its menu (6.4b) are available there too (#206).
6.6 Space previews the selected title in Quick Look, as in Finder, in every
    view: the files of the copy Open would open, starting with the book and
    with arrows to its maps or posters, or the cover when nothing is
    downloaded. Quick Look's own button opens the file in Preview; Space or
    Escape closes it.

## 7. Classification

7.1 Each title is classified automatically by game system: Pathfinder First
    Edition, Pathfinder Second Edition, Starfinder First Edition, Starfinder
    Second Edition, Adventure Card Game, or other. A DriveThruRPG title with a
    Pathfinder or Starfinder rule system that names an edition is that game.
    Otherwise it takes its first rule system of another game, such as Savage
    Worlds, even when its name says Pathfinder. The order in which
    DriveThruRPG lists the rule systems doesn't change the result.
7.2 Each title is classified by product type: adventure path, adventure,
    society scenario, quest, bounty, one-shot, Paizo Printables, rulebook,
    setting, player companion, maps, pawns, cards, game aids, fiction,
    community use, or other. Game aids (character sheets, screens, trackers)
    are given automatically only to character sheets, by name, since the
    stores give no type the classifier could go by; the user can choose it
    for the rest (7.7). Paizo Printables, a separate catalog of adventure packs, are
    recognized by their store category or name even though they are
    adventures. Paizo's ePub novels are fiction, whatever words their names
    hold.
7.3 Adventure path volumes record the campaign name, the volume number and the
    part within the campaign.
7.4 Society scenarios record their season (or year) and scenario number.
    Paizo Printables packs record their series, season and pack number, read
    from the store name when there is one, since not every download name
    carries the season.
7.5 The level range an adventure is written for is recorded: from the title or
    summary when one names it, otherwise from the storefront's starting level.
    That is a bracket of the store's search (1-4, 5-9, 10-14), so it can be
    wider than the adventure or end before it does.
    When a summary names both a range of ten levels or more and a single level,
    the range is the whole campaign's, and the single level counts.
7.6 The file formats of a title (PDF, ZIP, ePub) are recorded.
7.7 In a title's details the user can choose its product type and game system
    in place of the automatic ones. The menus mark the automatic value, and
    choosing it again goes back to it. The choices are kept on the device,
    survive a resync and removing the account, and win over the classifier
    everywhere: sidebar, filters, columns, search and what other apps are
    told.
7.8 Besides the games listed, the user can type a game's name. Names that
    differ only in case or spacing are one game, and a typed name that
    matches a game in the library takes that game's spelling. The sidebar,
    the filters and the game menu list the known games first, then the
    library's other games by name, and Other last.

## 8. Tags

8.1 The user can add and remove tags on a title.
8.2 Tags are stored with the catalog and survive a resync.
8.3 Tags are written to the title's downloaded files as Finder tags, both when
    a tag changes and when a file finishes downloading.
8.4 Finder tags added to a downloaded file outside the app are picked up as
    tags on the title when the app loads the catalog.
8.5 When the file with the tags, or the one with the chosen types and games
    (7.7), is there but can't be read, it is never written over: not at
    launch, and not by a change, which is refused. The user is told at launch
    and at each refused change, and can start over. That renames the file,
    never deletes it, and begins an empty one. A missing file is an empty
    one.
8.6 A type chosen in a later version, which this one doesn't know, leaves the
    other choices readable. The title keeps its automatic type, and the
    choice is stored again unchanged until the user chooses another type.

## 9. Quality

9.1 All logic outside SwiftUI view declarations lives in a library target with
    unit tests; line and region coverage of that target is at least 80%.
9.2 No account data, tokens or credentials are written to logs or committed to
    the repository.
9.3 The app does not change anything on the Paizo account.
9.4 Every request's user agent names the app, its version, its suite and the
    suite's website (`Scrollkeeper/<version> (Tableside Toolkit;
    +https://www.tablesidetoolkit.com)`) and no browser, so Paizo and
    DriveThruRPG can tell the app's traffic apart, measure it and block it if
    they ever have to.

## 10. iPad

10.1 The app also runs on iPad (iPadOS 18 or later) with the same catalog
     sync, artwork, grouping, classification, search, filters, three views,
     detail pane and tags as on the Mac.
10.2 The account is kept in the iPad's Keychain and the sign-in fields support
     Password AutoFill.
10.3 Downloaded files, covers and the library list are kept in the Tableside
     Toolkit's App Group, as on the Mac (app handoff 5 and 6), so Field Guide
     and Turnkeeper on the same iPad read them without a trip through the
     Files app. The Files app does not show the App Group; Share (10.4) puts
     a copy there. The first launch in the group moves the downloads that
     earlier versions kept in the app's Documents folder (scrollkeeper#52).
10.4 "Open" shows a downloaded file in a preview inside the app. "Share" hands
     it to the share sheet, which lists every app that accepts the file; this
     takes the place of "Open With" on the Mac.
10.5 A zip that the app does not keep (5.2a) is downloaded and then handed to
     the share sheet, from where it can be saved to Files or sent to another
     app.
10.6 Tags are kept in the app. iPadOS does not let an app set the Files app's
     tags on a file, so 8.3 and 8.4 apply to the Mac only.
10.7 Settings are reached from a button in the toolbar.
10.8 The Mac and the iPad each sync with Paizo on their own; catalog, tags and
     downloads are not shared between devices.
10.9 The iPad app runs on the iPhone too (iOS 18 or later), one screen at a
     time: the scopes, then the library. The bar holds the title, the
     filters, the downloads and a menu with the view (covers or list), Check
     for New Titles, Accounts… and Settings…, none of them in a submenu, since
     iOS closes those while titles load. The columns view needs more width than a
     phone has, so the list shows instead. Choosing a title opens its details
     as a sheet; closing it clears the choice, so the same title opens again.
     The downloads list stays a popover.

## 11. Paizo's Community Use Policy

11.1 The app is free. No feature depends on a payment.
11.2 The notice that Paizo's Community Use Policy prescribes is shown, in the
     policy's own wording, in the README, in the Mac app's About panel, in the
     About page that Settings opens on iPad and iPhone, and in the window About
     Scrollkeeper opens from the iPad's menu bar, which otherwise opens an
     empty window. The same places show the app's version, how to reach the
     author, which the policy asks for, and the privacy policy (#204).
11.3 The Mac app and the README link to a page for optional donations. The
     iPad app does not, because Apple restricts links to outside payment pages.
11.4 Cover images and product descriptions are shown unmodified. The app icon
     and other artwork of the app itself use no Paizo material.
11.5 The license notices of included third-party software are part of the app
     (its About page or panel) and of the repository (`THIRD-PARTY-NOTICES.md`).
11.6 Paizo's terms forbid removing copyright, trademark or other proprietary
     notices from its content. Product descriptions are therefore fetched and
     shown complete and unaltered, never shortened, since some end in such
     notices. Covers are shown whole, without cropping or rounded corners.
     Each description is followed by a credit to Paizo as its owner.
     Downloaded files are saved exactly as Paizo delivers them.

## 12. App updates

12.1 Scrollkeeper is updated through the App Store, on the Mac as on the iPad. It has no update check of its own
     (the Mac app's "Check for Updates…" and its launch-time check were removed after 2.2.0).

## 13. Demo mode

13.1 Launched with the argument `-ScrollkeeperDemo`, the app runs against an
     invented library served from inside the app. It is signed in from the
     start, contacts neither Paizo nor the Keychain, and keeps its data in a
     temporary folder that is empty at every launch. Its settings stay in
     memory, so it leaves no settings file of its own.
13.2 The demo library covers the product types and both second-edition games,
     with made-up titles, and each title has a cover drawn for it.
13.3 Demo downloads take several seconds, so that progress, waiting and
     canceling can be seen and tested.
13.4 The iPad UI tests run against demo mode.
13.5 Each demo download is a real PDF of its kind, so the other Tableside
     Toolkit apps can be tried with it (App Review included): placeholder
     lorem ipsum under real creature names, with drawn art and art from
     Paizo's Community Use Package (tabletop-kit's demo library):
     - maps on a one-inch grid, for Mapsmith;
     - adventures, scenarios and rulebooks with pictures and stat blocks,
       for Pluck;
     - monster pawns, Iconic hero pawns, tokens and Battle Cards, for Pawn
       Shop, Turnkeeper and Field Guide;
     - Field Guide's sample sourcebooks, Pathfinder's (Field Guide Sample
       Monster Core) and Starfinder's (Field Guide Sample Alien Core):
       placeholder lore for deities, creatures, ancestries and classes, with
       the creatures' real stat blocks (ORC) and Paizo blog art.
     Every file from tabletop-kit ends with a page saying it is from the demo
     library and what it holds (only the prose files say their text is lorem
     ipsum), and Paizo's Community Use notice.
13.6 The demo library also has the free titles every library gets (15), and
     downloads them and their covers (15.5) as a real library does: the only
     requests the demo sends outside the app.
13.7 On the Mac, the demo shares its downloads, covers and library list
     through the Tableside Toolkit's App Group, as a real library does (app
     handoff 5 and 6), but only when no real library is there, as on a
     reviewer's new Mac. It marks what it shares as the demo's, and the next
     launch with a real account removes it before using the folder. A real
     library is never touched.
13.8 Without an account, the library window offers to try the demo library,
     on the Mac, the iPad and the iPhone, so App Review and anyone curious can
     use the app without signing in. While it is open a banner says so, with
     Leave Demo, which returns to signing in and leaves none of the demo's
     own data behind (what it shared through the App Group stays for the
     other apps, as 13.7 says). The launch argument (13.1) still opens it.
13.9 While the demo is open, Accounts only says that this is the demo library
     and offers Leave Demo, after which it shows the user's own accounts. It
     takes no password, so nobody believes they signed in there (#186).

## 14. Checking for updated files

The app learns that Paizo has replaced a file only by reading that edition's
record again. These checks are kept small and do not grow with the size of the
library, so that a customer who has downloaded everything puts no more load on
Paizo than one who has downloaded a little.

14.1 Only downloaded editions are checked; an update matters for nothing else.
14.2 Opening a title's details checks its downloaded editions, unless they
     were checked within the last day.
14.3 When the app opens and after each refresh (2.6), it checks downloaded
     editions in the background: at most 50 in any 24 hours, two at a time,
     and none that was checked within the last day.
14.4 When more editions are due than the allowance covers, those most overdue
     go first. A recent edition (released, updated or added to the library
     within the last year) is due every 7 days, any other every 30 days.
14.5 A background check stops at the first error and says nothing; the next
     one carries on.
14.6 With more than 900 downloaded editions, checking them one by one would
     cost Paizo more than listing the library. The background check then does
     no single lookups; instead the app runs a full sync every 30 days, two
     pages at a time.
14.7 Any full sync counts as a check of every edition.
14.8 A check also takes over the file's current name and location at Paizo,
     so that "Update" downloads the new file.
14.9 Settings shows when update dates were last checked.
14.10 The numbers in this section live in one place in the code
      (`UpdateCheckPolicy`), so they can be tuned together.

## 15. Free titles

Some free Paizo downloads are useful to every library but aren't in Paizo's
library listing. Field Guide reads two of them for deities' lore.

15.1 Every synced library lists the Divine Mysteries Web Supplement (every
     deity's stat lines) and the Gods & Magic Web Supplement (divine
     intercessions) as titles of their own, with their own summaries.
15.2 They download from their public address, with no sign-in and no request
     to Paizo's library.
15.3 They are never stored with what Paizo lists, so a full sync (2) never
     drops them, and they're never looked up in the store or checked for
     updates (14).
15.4 A library that hasn't been read yet still lists nothing.
15.5 Each shows the cover of the book it supplements, unaltered: Lost Omens
     Divine Mysteries for the Divine Mysteries Web Supplement, Lost Omens Gods
     & Magic for the Gods & Magic Web Supplement. A cover is downloaded once;
     one that fails to download leaves the placeholder until the next
     launch.

## 16. The Mac App Store build
16.1 `CHANNEL=appstore scripts/build-app.sh` builds the Mac App Store package from the same sources as the disk image,
     compiled with `-DAPP_STORE`, using tabletop-kit's `package-appstore.sh`.
16.2 That build has no Ko-fi link: not in the Help menu nor in About (guideline 3.1.1). The build script fails if the
     binary still names `ko-fi.com`.
16.3 Both channels carry a privacy manifest (`PrivacyInfo.xcprivacy`) that declares no tracking and no collected
     data, and the two required-reason APIs the app uses: user defaults (`CA92.1`) and file timestamps (`C617.1`).
16.4 Both declare `ITSAppUsesNonExemptEncryption` as false, a copyright line, and the real version; the build number
     (`BUILD_NUMBER`) is separate from the version: it is the number of commits on main
     (scripts/version.sh), the same on the Mac and the iPad, so it increases with every merge and every upload.
     The version is the one in the `VERSION` file, which names the release being worked toward.
16.5 The entitlements are the sandbox, network client, chosen download folder, its bookmark and the App Group, each
     with a use to name in review. No build asks for the Downloads folder.
16.6 `PRIVACY.md` is the privacy policy, linked from the Help menu on the Mac and from About on both platforms.

## 17. DriveThruRPG

17.1 The accounts (1.1) have a DriveThruRPG account beside the Paizo Library one: the user pastes an application
     key made in their DriveThruRPG account settings, linked from the sign-in form. The key is checked with
     DriveThruRPG before it is kept, without replacing the key in use, stored in the Keychain (server
     `api.drivethrurpg.com`) and sent only to `api.drivethrurpg.com`. An empty key is refused without a request.
     Sign Out deletes the key and keeps the titles (1.5).
17.2 Either account alone loads a library; with both, the two are synced side by side and shown as one. A title
     bought from both stores is one title with the editions of each, named as Paizo names it.
17.3 A DriveThruRPG product is tied to Paizo's SKU when DriveThruRPG gives one. A Paizo-published product
     without one is looked up by name in Paizo's store and tied to a SKU whose name matches. Anything else is a
     title of its own (`dtrpg-<product id>`), classified from DriveThruRPG's rule system and product type filters.
17.4 A book the user owns stays classified when DriveThruRPG takes it off sale: details learned while it was on
     sale are kept on the device (`dtrpgproducts.json`), and a product refused from the start is described from
     the library listing (cover, short description, filters). A refusal is kept only once some lookup has
     succeeded since launch, so a blocked client doesn't freeze every book as listing-only.
17.5 A failed lookup is asked again at the next sync; when DriveThruRPG answers busy, lookups pause for ten
     minutes.
17.6 With more than one store set up, the sidebar has a Store section and the filters a Store row; a title
     from both stores matches either. Every edition then says which store it comes from. The filter is
     cleared when only one store is left.
17.7 Quick download prefers paizo.com's edition between equally good ones. A DriveThruRPG copy never renames a
     Paizo file: its file name always ends in " (DriveThruRPG)", so it doesn't change when Paizo lists a namesake.
17.8 The status bar shows each running sync with its store's name; a DriveThruRPG full sync, which has no total,
     counts the downloads listed and the pages read. A sync that failed has Try Again beside its message, which
     starts only that store's sync, as the kind it was (#221). It isn't offered while only the user can help, as
     after a refused password. The message stays until that store's next sync, a sign-in or Sign Out. Stores that
     failed with the same words, as when the device is offline, share one message, and its Try Again asks each of
     them (#232). A failure that leads to Accounts is never shared.
17.9 The demo library is signed in to both stores: its DriveThruRPG part adds a third-party adventure and a copy
     of a demo Paizo rulebook, found by name in the demo's Paizo store.

## 18. MyMiniFactory

18.1 MyMiniFactory's API can't list or download purchases, and its website lets only a browser in (Cloudflare
     answers any other client with a challenge). So Scrollkeeper never asks MyMiniFactory for anything by itself:
     the user browses their MyMiniFactory library in a browser inside Scrollkeeper, which they see, and clicks its
     own Download buttons. Scrollkeeper files what that browser downloaded.
18.2 Only PDFs are kept: of a zip, the PDFs it holds (not a Mac's `__MACOSX` copies), unpacked into the edition's
     folder; a PDF as it is. A download with no PDF (miniatures) is removed and the user told so. An entry of a
     zip whose path would leave the edition's folder is skipped.
18.3 Each download is one MyMiniFactory edition, kept on the device (`myminifactory.json`); these are the
     MyMiniFactory part of the library, and stay at the next launch. A download of the same archive replaces the
     earlier one. The list is the only copy, so one that is there but can't be read (written by a newer version)
     is a failure the sync reports: no title is dropped and the file is never written over.
18.4 A download whose file name starts with a Paizo SKU (`PZO14502-E …`, `PZO12001 …`) joins Paizo's title of
     that PDF (`PZO14502E`, `PZO12001E`); an older SKU with a part number (`PZO9500-6E`) doesn't. Anything else is a title of its own, named after the file without its
     extension, SKU or trailing "PDF".
18.5 A MyMiniFactory edition is never downloaded by Scrollkeeper itself: asking for one that isn't on the device
     says to download it in the MyMiniFactory browser.
18.6 The first kept download adds MyMiniFactory as a store, as Add MyMiniFactory in Settings does; no secret is
     stored for it. Removing it forgets its editions and the records, and keeps the files.
18.7 The filters' Store row offers only the stores that are set up.
