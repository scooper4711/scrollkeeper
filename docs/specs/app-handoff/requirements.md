# App Handoff — Requirements

Other Tableside Toolkit apps can ask Scrollkeeper for a title the user owns.
Scrollkeeper downloads it if needed and opens it in the app that asked. The
first such app is Mapsmith, which lets the user pick a map by name; Pluck
does the same for any title with a PDF.

## Glossary

- **Requesting app**: a Tableside Toolkit app that asks Scrollkeeper to open a
  title, such as Mapsmith.
- **Map index**: a file Scrollkeeper writes that lists the map titles the user
  owns, for requesting apps to search.
- **Title index**: a file Scrollkeeper writes when a requesting app asks for
  it, listing the titles that app can open, and hands to the app.

## 1. Map index

1.1 Whenever the catalog changes, the Mac app writes the map index to
    `<data folder>/Shared/maps.json`, where the data folder is
    `~/Library/Containers/io.github.scooper4711.Scrollkeeper/Data/Library/Application Support/Scrollkeeper`
    in the App Sandbox. Only Mapsmith 1.1 and earlier, which ran outside the
    sandbox, read it, from `~/Library/Application Support/Scrollkeeper`, where
    it no longer is once Scrollkeeper runs in the sandbox.
1.2 The index lists every title classified as Maps that has an edition that
    can be downloaded with one click. Titles that are only an image pack or
    have no file attached are left out.
1.3 Each entry gives the SKU, the title, the series and number when
    classification found them, and whether an up-to-date copy is on disk.
1.3a The index is rewritten when a download finishes or a copy becomes out of
    date, so a requesting app can show which titles still need downloading.
1.4 The index has a format version and the time it was written. A requesting
    app that does not know the version must not guess at its contents.
1.5 The index is rewritten only when its entries change.
1.6 The index holds titles and SKUs only: no account email, token or file
    location (9.2 of the library-manager requirements).

## 2. Open request

2.1 The Mac app handles URLs of the form
    `scrollkeeper://open?sku=<SKU>&app=<app key>`.
2.2 The app key must name a known requesting app: `mapsmith` or `pluck`. Any other key is refused with an alert, so a link cannot make
    Scrollkeeper start an arbitrary application.
2.3 Scrollkeeper picks the edition the quick actions would pick (5.x): the
    single file first, a PDF over other formats, never an image pack.
2.4 When that edition is on disk and up to date, its files are opened at once.
    Otherwise it is downloaded first, through the normal download queue
    (5.3: at most five at a time), and opened when the download finishes.
2.5 Only files the requesting app can open are sent to it; for Mapsmith these
    are PDFs and images, and for Pluck PDFs. When an archive unpacks to several, its PDFs are sent
    if it has any, otherwise all its images. Map packs repeat the PDF's pages
    as images at half the resolution (150 against 300 ppi), so the images add
    only duplicate windows.
2.6 While a download runs, Scrollkeeper shows the title, so its progress is
    visible.
2.7 When the request cannot be met, Scrollkeeper says why in an alert: the
    title is not in the library (and no store's account is signed in, or the
    title's own store has no account, which it then names; for a Paizo title,
    which DriveThruRPG may sell too, it also says to check for new titles),
    it has no edition
    to download, the download failed, the requesting app is not installed, or
    the download holds no file the requesting app can open. When the
    requesting app is not installed, the alert offers its page in the Mac App
    Store.
2.8 One request handles one title (5.3b).
2.9 The iPad app registers the `scrollkeeper` link, so another toolkit app
    can see that it is installed and bring it forward, in the window it has.
    It handles open and download requests (2.1, 2.10) alike: it checks the app
    key (2.2), shows the title (2.6), downloads it when needed as 2.3 and 2.4
    describe, and says why in an alert when it can't (2.7). It opens nothing in
    the other app and sends no status links: the other app finds the title in
    the shared library once it is on disk. Any other link, such as a bare
    `scrollkeeper://` or an index request, only brings the app forward.
2.10 The Mac app also handles `scrollkeeper://download?sku=<SKU>&app=<app key>`:
    the same as an open request, except that nothing is opened and the
    library window's selection is left alone. The requesting app learns that
    the download finished from a status link (4.2), or, for Mapsmith 1.1 and
    earlier, from the map index (1.3a).

## 3. Title index request

3.1 The Mac app handles `scrollkeeper://index?app=<app key>`. It names no
    title.
3.2 Scrollkeeper waits until its catalog is read, then writes the title index
    for that app to `<data folder>/Shared/<app key>.scrollkeeperindex` and
    opens it with the app. Being opened with the file gives a sandboxed app
    access to it, which reading Scrollkeeper's folder would not (1.1).
3.3 The index lists every title with an edition that can be downloaded with
    one click and that the app can open: a file of a type it accepts, or a zip
    of documents, which may hold some. Mapsmith's index lists only maps; Pluck's
    lists every such title. Each entry gives the SKU, the title,
    the product type, the series and number when classification found them,
    and whether an up-to-date copy is on disk.
3.4 Like the map index, it has a format version and the time it was written,
    and holds titles and SKUs only (1.4, 1.6).
3.5 The file has its own type, `io.github.scooper4711.scrollkeeper.index`
    (extension `scrollkeeperindex`, conforming to JSON), which Scrollkeeper
    declares and requesting apps import, so Launch Services can open it with
    them.
3.6 Before a catalog exists the request is refused with an alert that says to
    sign in.
3.7 The written indexes are deleted when the library is removed, when another
    account's titles replace the list, and at every launch. Signing out keeps
    them, as it keeps the library. One that can't be deleted stops nothing
    else: Remove Library says so, and the next launch tries again.

## 4. Status for the requesting app

4.1 A requesting app may show how its request is going itself, so the user
    need not look at Scrollkeeper. Pluck and Mapsmith both do.
4.2 For such an app, Scrollkeeper opens links in the app's own scheme, in the
    background: `<scheme>://handoff?sku=<SKU>&state=downloading&fraction=<0…1>`
    while the title downloads (at most once per whole percent), `state=done`
    just before the files are opened, and `state=failed&reason=<text>` when
    the request cannot be met, with the text of the alert (2.7, 3.6). A failed
    index request has an empty SKU.

## 5. Shared download folder

The Mac app runs in the App Sandbox and keeps its downloads in a folder the
Tableside Toolkit apps share (scrollkeeper#22). The iPad and iPhone app does
the same in the iOS App Group (scrollkeeper#52, 10.3 of the library-manager
requirements); there the download folder can't be changed, so 5.3 is Mac only.

5.1 Scrollkeeper's default download folder is in a folder shared by the
    Tableside Toolkit apps, so that an app that imports many titles at once,
    such as Pawn Shop, Field Guide or Turnkeeper, can read the downloads
    without the user pointing it at them.
5.2 The first time it runs in the sandbox, Scrollkeeper moves the downloads in
    its old default folder (on an iPad, its Documents folder) into the shared
    folder. Nothing is downloaded again, and the move takes no longer than
    renaming each title's folder. If the move fails, what had moved goes back
    and the old folder stays the download folder.
5.2a A build that is not signed by the toolkit's team, such as an ad hoc
    development build, cannot use the shared folder; it keeps its downloads
    in its own container.
5.3 A download folder the user chose stays where it is. Other apps then ask
    the user for it, as they do today.
5.4 Only Scrollkeeper writes to the shared folder; other apps only read it,
    with the same layout as the download folder:
    `<title>/<edition name>.<ext>` and `<title>/<edition name>/`.
5.5 An app that reads the shared folder looks there first and asks the user
    for a folder only when it is missing or empty: when Scrollkeeper is not
    installed, has not yet run in the sandbox, or downloads to a folder the
    user chose.
5.6 Apps that open one title at a time, such as Mapsmith and Pluck, keep
    asking through the handoff (2, 3), which also downloads what is missing.

## 6. Shared library list and covers

So the other toolkit apps need not work out titles from folder names,
Scrollkeeper shares what it knows about the library next to the downloads
(scrollkeeper#51), on the Mac and the iPad alike.

6.1 The cover artwork is kept in the shared folder, where any toolkit app can
    show it. Covers already fetched move there with the downloads (5.2).
6.2 Whenever the library or what is on disk changes, Scrollkeeper writes a
    library list to the shared folder. It lists every title with an edition
    that can be downloaded with one click: the SKU, the title, the product
    type, the game, the series, number and level range when classification
    found them, the cover when one is stored, and whether an up-to-date copy
    is on disk.
6.3 For each such edition the list gives its name and kind, where it is kept
    relative to the download folder (a file, or the folder an archive is
    unpacked into, 5.4), whether it is on disk, and whether Paizo has updated
    it since.
6.4 The list says whether the downloads are in the shared folder or in a
    folder the user chose, and gives that folder's path, so an app that has to
    ask the user for it (5.3) can start there.
6.5 Like the indexes (1.4, 1.5), the list has a format version and the time it
    was written, is written only when its contents change, and is not written
    before a catalog exists. It holds no account email or token (9.2 of the
    library-manager requirements); unlike them it gives file locations, which
    only the toolkit apps can read.
6.6 After each write Scrollkeeper tells the other apps the list has changed,
    so they can refresh without checking for it.
6.7 Nothing is shared in demo mode, or by a build outside the shared folder
    (5.2a).
