# Scrollkeeper Privacy Policy

Effective December 26, 2026. This policy covers Scrollkeeper for Mac, iPad and iPhone.

**Scrollkeeper collects no data.** It has no account of its own, no analytics, no advertising, no tracking and no
third-party code that reports anything. Nothing you do in the app is sent to the developer.

## Your Paizo Library account

Scrollkeeper signs in to store.paizo.com with the email address and password you give it, to list the digital titles you
own and download them. Your email address and password are kept in the Keychain on your device and go only to
Paizo. The sign-in session is kept in memory and ends when you sign out or the app closes. Paizo learns what any sign-in and
download tells it, under Paizo's own privacy policy; the developer sees none of it.

Sign Out, in your Paizo Library account under Accounts, removes your email address and password from the Keychain.

- **In versions before 2.3.0**, it also removes your Paizo titles from your device; their cover pictures and descriptions go
  too unless your DriveThruRPG account is still set up.
- **From version 2.3.0 on**, the list of your Paizo titles, their cover pictures and their descriptions stay on your
  device, so signing out and in again costs nothing, and anyone who uses the device can see them. The list goes when
  another Paizo Library account signs in, with the cover pictures and descriptions unless a DriveThruRPG account is
  set up or its titles are listed too. All of it goes when you choose Remove Library from This Device. On a Mac, a list
  made for another app can remain (see "Other apps on your device").

In every version, your tags, the types and games you chose for titles, and the files you downloaded stay.

The demo library needs no account and signs in to nothing. Only the free Paizo titles in it are real: their covers, and
their files if you download them, come from the public servers Paizo keeps them on.

## Your DriveThruRPG account

If you add a DriveThruRPG application key under Accounts, Scrollkeeper uses it to list the titles you bought on
DriveThruRPG and download them. The key is kept in the Keychain on your device and goes only to
api.drivethrurpg.com. What DriveThruRPG answers to it, which holds your name, email address and addresses there, is
kept in memory only, until you sign out or the app closes. Scrollkeeper also asks api.drivethrurpg.com for each
product's public details.

For Paizo's books you bought on DriveThruRPG, Scrollkeeper asks Paizo's store for their details by product number, or
searches it by the book's name, so they are sorted as if bought from Paizo. Paizo gets the number or the name, and
nothing about your DriveThruRPG account. While you are signed in to your Paizo Library account too, these requests can
go through that sign-in, so Paizo may be able to tell that they are yours. DriveThruRPG learns what any sign-in and
download tells it, under its own privacy policy; the developer sees none of it.

Sign Out, in your DriveThruRPG account, removes the key from the Keychain.

- **In versions before 2.3.0**, it also removes your DriveThruRPG titles from your device, with the product details it looked
  up; their cover pictures and descriptions go too unless your Paizo Library account is still set up.
- **From version 2.3.0 on**, the list of your DriveThruRPG titles, their cover pictures and their descriptions stay on
  your device, as for Paizo. The details of the DriveThruRPG products the app has listed stay too, until it recognizes
  another DriveThruRPG account by what that account owns, or until you remove the library.

In every version, your tags, the types and games you chose for titles, and the files you downloaded stay.

## Removing your library from a device

From version 2.3.0 on, Remove Library from This Device, under Accounts, signs you out of both stores and removes the
list of your titles, their cover pictures and descriptions, and the DriveThruRPG product details. Your tags, with the
types and games you chose, and the downloads Scrollkeeper knows of go too if you choose so there. On a Mac, removed
files go to the Trash; on an iPad and iPhone they are deleted for good. Finder tags on files you keep stay with the
files, and a list made for another app can remain (see "Other apps on your device").

## What stays on your device

- **Your library list, cover pictures, descriptions, tags and the types and games you chose for titles** are saved
  on your device, and so are the
  DriveThruRPG product details Scrollkeeper looked up, so a book taken off sale stays sorted.
- **On a Mac, your tags are also Finder tags** on the files you downloaded, so anyone who gets such a file can see them.
- **The files you download** are saved on your device: on a Mac in the folder you choose, on an iPad and iPhone in the
  folder described under "Other apps on your device". Scrollkeeper never uploads them.
- **Which account the list belongs to** is saved on your device from version 2.3.0 on, so the app can tell whether the
  same Paizo Library account signs in again. The file, `libraryOwners.json`, doesn't hold your email address but a
  code computed from it (a SHA-256 hash). The code doesn't show the address, but someone who has the file and already
  knows an address can check whether it is the same one.
- **What an earlier account downloaded** is noted on your device from version 2.3.0 on, when another account signs in or
  you remove the library: the names and sizes of the files and, after a change of Paizo Library account, the same kind
  of code (`formerDownloads.json`). Scrollkeeper uses it to offer to remove those files, and removes none without
  asking.
- **Whether Paizo refused your saved password, or DriveThruRPG your application key,** is remembered on your device from
  version 2.3.0 on, so Scrollkeeper doesn't send it again. Signing in or signing out clears it.
- **Your settings**, such as the view you last used, are saved on your device.

If you back up your device, for example to iCloud, the backup can hold what Scrollkeeper saved, like any app's data. It
is then subject to the privacy policy of whoever keeps the backup.

Before you delete the app, sign out of your accounts: deleting it can leave your email address and password, or your
application key, in the Keychain. To take your library away too, from version 2.3.0 on, choose Remove Library from This
Device first, and the downloads with it. Otherwise, some of it stays:

- **On an iPad and iPhone**, your downloads, the cover pictures and the list of your titles stay while one of the
  developer's other apps is installed, because they are in the folder the apps share. The rest is deleted with the app.
- **On a Mac**, macOS keeps the app's saved data in the Containers folder of your Library folder until you delete the
  folder named Scrollkeeper there. The cover pictures, the list of your titles and your downloads are in the Group
  Containers folder of your Library folder, in a folder whose name ends in "tableside". Downloads you saved to a folder
  of your own stay there.

## Network

Scrollkeeper contacts Paizo's servers, and DriveThruRPG's if you add a key (and the servers either store sends it
to for files and cover pictures), to sign in, read your library, look up its titles, see whether a file you downloaded
has been updated, and download titles. When it opens, with or without an account, it also loads the covers of two free
Paizo titles it doesn't have yet from the public servers Paizo keeps them on. Those servers see your internet address,
as with any website. Scrollkeeper contacts no one else.

Links you click, such as Paizo's Community Use Policy, open in your browser, under the browser's and that website's own
privacy policies.

## Other apps on your device

The cover pictures, the list of your titles and, unless you chose another folder on a Mac, your downloads are kept in a
folder Scrollkeeper shares with the developer's other apps (Pluck, Mapsmith, Pawn Shop, Field Guide and Turnkeeper), so
they can open the titles you own. Those apps can also ask Scrollkeeper to download a title. All of this stays on your
device; each app's own policy covers what it does.

On a Mac, when Pluck, Mapsmith or Field Guide asks which titles you own, Scrollkeeper also writes a list of them for
that app into its own saved data: names and product numbers, no account details. That list can remain after you remove
the library or another account signs in, until you delete the Scrollkeeper folder in the Containers folder of your
Library folder.

## Versions downloaded from GitHub

Scrollkeeper comes from the App Store. Older versions, downloaded from GitHub as a disk image, can check GitHub for a
newer release when they open, if you leave that setting on. The check sends GitHub the same request any web browser
would; the developer sees nothing of it.

## Crash reports

If you choose to share analytics with app developers in your device's settings, Apple may send crash reports for
Scrollkeeper to the developer. These are governed by Apple's privacy policy and contain no personal data from the
app.

## Children

Scrollkeeper collects no data from anyone, including children.

## Changes and contact

Changes to this policy will be posted here, with a new effective date. Questions go to the
[issue tracker](https://github.com/scooper4711/scrollkeeper/issues).
