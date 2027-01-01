# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Choose several values in one filter: Adventure Path with levels 1, 2 and 3 shows the adventure paths for any of
  those levels.
- The filters open in a panel that stays open while you choose, and a line above your titles says which filters are
  on, with a button to clear them.
- When you sign in with another account, Scrollkeeper offers to remove the files the earlier account downloaded,
  and says how many there are and how large. It never removes them without asking.
- Remove Library from This Device, under Accounts, for when you give a device away. You choose whether your tags and
  your downloaded files go too.
- About on iPad and iPhone shows which version you have, and links to where you can reach the author.
- When one store can't be reached, Try Again beside the message asks only that store, not the others too. When no
  store can be reached, as when you're offline, there is one message for all of them.

### Changed

- When many titles start the same way, such as "Pathfinder Flip-Mat Classics", the list shows that part in small text
  above the rest of the title, so you see at once which one it is. Long titles take two lines.
- On the Mac, About is only in the Scrollkeeper menu, no longer in Settings too. It now has the software licenses.
- When Paizo's answer can't be read, Scrollkeeper says to try again in a few minutes before suggesting that
  Paizo's website has changed.
- Signing out keeps your list, covers and everything you downloaded, so signing out and in again costs nothing.
  While you are signed out, your downloaded books still open. The list goes only when another Paizo account signs in,
  and your downloaded files stay even then.
- The Mac app no longer has Check for Updates… or its check at launch: Scrollkeeper is updated through the App
  Store, as on the iPad.

### Fixed

- Adventures show the levels their description names, such as 4–11 or 8. Before, many showed 1–4, 5–9 or 10–14, the
  brackets of Paizo's store, and the level filter found the wrong ones.
- On the Mac, clearing a search or a filter, or sorting by a column, no longer freezes the app in a long library.
- When you have scrolled far down and then search, set a filter or choose something in the sidebar, your library starts
  at the first title found. Before, it could open near the end.
- On iPhone, Accounts and Settings are straight in the More menu. They were in a menu inside it that kept closing while
  your titles loaded.
- In the demo library, Accounts no longer looks like your own and no longer takes a password. It says that this is the
  demo, and offers to leave it.
- VoiceOver reads each cover in the grid as one button, with its title, whether it is selected, and whether it is
  downloaded or has a newer version.
- On iPad and iPhone, the small buttons on a title's page and in Downloads are easier to hit, and VoiceOver says what
  they do.
- Starfinder Player Core and Lost Omens: Draconic Codex no longer show downloads named "Test" or "Accidental
  duplicate package - disregard": they are named after the book, and a file already downloaded is renamed to match.
- Your tags, and the types and games you chose, are no longer lost when Scrollkeeper can't read their file, for
  example after going back to an older version. The app tells you, leaves the file as it is, and lets you start over.
- Asking for a title from another Tableside Toolkit app works without a Paizo account, for your DriveThruRPG titles
  and the free ones. When the title isn't in your library and its store has no account here, the message says which
  account to add.
- New titles no longer stay missing when Check for New Titles is cut off partway, for example by a lost connection. The
  next check finds the rest.
- When Paizo no longer accepts your password, for example because you changed it on their website, Scrollkeeper
  stops using it and asks you to update it under Accounts. Before, it tried the old one again by itself.
- When Paizo doesn't answer a sign-in, Scrollkeeper tries it once more by itself, and then waits until you load your
  library, check for new titles or download something.
- When DriveThruRPG no longer accepts your application key, for example because you removed it there, Scrollkeeper stops
  using it and asks for a new one. Before, it tried the old one again by itself.
- When Scrollkeeper can't sign in and a new password or key may help, the line that says so has a button that opens
  Accounts.
- When Paizo turns the connection away, as it does with some VPNs, the message says so, and that your password isn't the
  reason.
- When DriveThruRPG doesn't answer, the message no longer says that Paizo's website didn't.
- On the Mac, a download you delete goes to the Trash, and so does the old one when you update a book or download it
  again. Before, a file of your own in a book's folder was deleted with it. Where there is no Trash, as on some network
  drives, Scrollkeeper asks before it deletes a download for good.
- When a download can't be deleted or can't go to the Trash, Scrollkeeper says why.
- Scrollkeeper no longer stalls for a moment, again and again during a sync, when you have downloaded zips with hundreds
  of files.
- Starting the app no longer shows "No Account" for a moment when you have an account.

## [2.2.0] - 2026-12-19

### Added

- Your DriveThruRPG library: add an application key in Settings, and the titles you bought there join your Paizo
  library. A book bought from both stores is one title, Paizo's books are sorted as if bought from Paizo, a book
  taken off sale stays sorted, and with both stores you can filter by store.
- Choose a title's type and game system in its details when Scrollkeeper sorted it wrong; the menus mark the
  automatic choice, so you can go back to it. A new type, Game Aids, is there for character sheets, screens and
  the like.
- DriveThruRPG titles from other games are sorted by the game DriveThruRPG names, such as Savage Worlds, instead of
  all under Other, and you can type a game for a title that has none.

### Changed

- On the Mac, when Mapsmith, Pluck or Field Guide asks for a title but isn't installed, the alert offers its page in
  the App Store.
- Accounts work as in the other Tableside Toolkit apps: on the Mac in Settings, under Accounts; on iPad and iPhone
  under Accounts… in the Settings menu. The Paizo account is now the Paizo Library account, Remove Account is
  now Sign Out…, and a new password is checked before it replaces the one that works.
- Character sheet packs are sorted under Game Aids instead of their product type, starter sets and quickstarts under
  Rulebooks, and card packs under Cards.

### Fixed

- The Pathfinder Tales novel "Hell's Pawns", and any Paizo ePub novel, is sorted under Fiction, not Pawns.
- Trying the demo library no longer leaves a new settings file in `~/Library/Preferences` on your Mac each time.
- Signing in to another Paizo Library account, or signing out and in as someone else, now lists only that account's
  titles instead of keeping the first account's.

[2.2.0]: https://github.com/scooper4711/scrollkeeper/releases/tag/v2.2.0

## [2.1.0] - 2026-12-08

### Changed
- Requires macOS 15, iPadOS 18 or iOS 18
- Scrollkeeper tells paizo.com that it is Scrollkeeper, with its version and project page, and no longer names a
  browser as well

### Fixed
- On the iPad, the details no longer open empty over the library at launch, where they covered Try the Demo
  Library

[2.1.0]: https://github.com/scooper4711/scrollkeeper/releases/tag/v2.1.0

## [2.0.1] - 2026-11-21

### Fixed
- Run the iPad UI tests on a fresh simulator
- Keep a plain bookmark of the download folder when a scoped one can't be made
- Download the title another app asks for on the iPad
- Show the About screen from the iPad's menu bar
- Register the scrollkeeper link in the iPad app
- Work around a Swift 6.3 compiler crash in the sidebar
- Keep the iPhone on the sidebar after Back from the library

### Changed
- Run the real Keychain test only in a desktop session
- Update tabletop-kit to 1.11.4
- Time out CI jobs instead of waiting 6 hours
- Pin the GitHub actions to commit hashes
- Run the tests on the self-hosted Mac mini
- Require tabletop-kit 1.5.0
- Require tabletop-kit 1.4.1
- Require tabletop-kit 1.4.0
- Drop the AI disclosure rule from CONTRIBUTING
- Number every build by the commits on main
- Number every build by the commits on main
- Have the iPad app download requested titles
- Use tabletop-kit 1.3.0
- Specify About in the iPad's menu bar
- Specify the scrollkeeper link on the iPad

[2.0.1]: https://github.com/scooper4711/scrollkeeper/releases/tag/v2.0.1

## [2.0.0] - 2026-11-13

### Added
- Add Field Guide's Starfinder sample to the demo library
- Show the free web supplements with their parent books' covers
- Describe the shared download folder on the iPad
- Put iPad downloads in the Tableside App Group
- Make the demo maps Flip-Mat size and illustrate the sample
- Add the privacy policy and link it from Help and About
- Drop the Downloads entitlement from the App Store build
- Build Scrollkeeper for the Mac App Store without its updater
- Offer the demo library on the sign-in screen
- Serve real PDFs in the demo library
- Name the download folder in Settings
- Share the library list and covers with the toolkit apps
- Run Scrollkeeper in the App Sandbox
- Let Field Guide ask Scrollkeeper for titles
- Offer Paizo's free deity supplements in every library

### Fixed
- Make the iPad UI tests hold up on a slow simulator
- Download a file saved elsewhere in the temporary folder
- Open Device Hub after starting the iPad simulator
- Say what went wrong when Paizo's site changed or is unreachable
- Scroll to the demo title in the iPad UI tests
- Forget the library when the account is removed
- Open Pluck by its capitalized bundle ID
- Put the packages' resources in the app

### Changed
- Move the iPad downloads to the App Group in the specs
- Allow Community Use art and ORC rules text in the demo files
- Say what deleting the app leaves on a Mac
- Bump SonarSource/sonarqube-scan-action
- Redraw the demo pawns
- Specify the demo library on the sign-in screen
- Add the demo library's PDFs
- Specify the demo library's PDFs and sharing
- Name the download folder in Settings
- Use tabletop-kit 0.16.0
- Use TablesideShared for the App Group and library list
- Specify the sandboxed app and its shared download folder
- Welcome signed commits without requiring them
- Add a contributing guide
- Bump SonarSource/sonarqube-scan-action

[2.0.0]: https://github.com/scooper4711/scrollkeeper/releases/tag/v2.0.0

## [1.5.0] - 2026-10-20

### Added
- Name the app's version and project in its user agent
- Run the iPad app on the iPhone too

### Fixed
- Name the iPhone in the downloads settings

[1.5.0]: https://github.com/scooper4711/scrollkeeper/releases/tag/v1.5.0

## [1.4.1] - 2026-10-20

[1.4.1]: https://github.com/scooper4711/scrollkeeper/releases/tag/v1.4.1

## [1.4.0] - 2026-10-20

### Added
- Keep the chosen download folder as a bookmark
- Send Mapsmith status links and list only its maps
- Tell requesting apps how their download is going
- Hand requesting apps a list of titles they can open

### Fixed
- Open Mapsmith by its new bundle ID
- Answer requests in the app delegate, not the window
- Open no extra window for a request that launches the app

### Changed
- Make the stop-at-the-first-failure check deterministic
- Plan the shared App Group download folder
- Group Dependabot security updates
- Give Mapsmith status links and a maps-only index
- Specify title index requests and status links

[1.4.0]: https://github.com/scooper4711/scrollkeeper/releases/tag/v1.4.0

## [1.3.0] - 2026-10-18

### Added
- Preview the selected title with Space
- Show how far a refresh has got

### Fixed
- Open the book before its maps and posters
- Put Paizo Printables in a category of their own
- Bundle the universal binary from where SwiftPM built it

### Changed
- Specify Space to preview a title
- Specify Printables, refresh progress and book-first open
- Allow trial release builds run by hand
- Remove the empty 1.2.1 changelog entry

[1.3.0]: https://github.com/scooper4711/scrollkeeper/releases/tag/v1.3.0

## [1.2.0] - 2026-10-15

### Added
- Send only the PDFs of map packs that also hold images
- Tell other apps which maps are downloaded
- Open titles in other apps from scrollkeeper links
- Resolve open requests from other apps
- Write an index of owned maps for other apps

### Fixed
- Find the test bundle under newer SwiftPM layouts
- Enable file sharing in the iPad app's Info.plist
- Stop the iPad install when its build fails

### Changed
- Match the handoff design to the code
- Describe opening maps from Mapsmith
- Add app handoff spec
- Say the toolkit is Mac apps, two also on the iPad
- Rename the suite the Tableside Toolkit
- List every Society Toolkit app
- Remove the statement about the use of AI
- Open the README with the problem Scrollkeeper solves
- Add the Society Toolkit section to the README

[1.2.0]: https://github.com/scooper4711/scrollkeeper/releases/tag/v1.2.0

## [1.1.0] - 2026-10-03

### Added
- Check a title's downloads when it is opened
- Check downloaded files for updates within an allowance
- Add the policy and lookup for update checks
- Download and open titles from the grid and list

### Fixed
- Make the downloads button work while downloading on iPad
- Resume downloads that were cut off
- Open the downloads list while downloads are running
- Keep the download buttons readable in a narrow details pane

### Changed
- Specify checks for updated files
- Updating screenshot
- Remove merge commits from the 1.0.0 changelog

[1.1.0]: https://github.com/scooper4711/scrollkeeper/releases/tag/v1.1.0

## [1.0.0] - 2026-10-02

### Added
- Check for updates when the app opens
- Check for updates and offer to download the new version
- Flag downloads that Paizo has updated since the user last downloaded
- Show the release date in a title's details

### Changed
- Various documentation updates
- Add SonarCloud analysis, Dependabot updates and README badges

[1.0.0]: https://github.com/scooper4711/scrollkeeper/releases/tag/v1.0.0

## [0.1.0] - 2026-10-02

### Added
- Initial release

[0.1.0]: https://github.com/scooper4711/scrollkeeper/releases/tag/v0.1.0
