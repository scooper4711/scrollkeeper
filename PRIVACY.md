# Scrollkeeper Privacy Policy

Effective December 25, 2026. This policy covers Scrollkeeper for Mac and iPad.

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
  set up or its titles are listed too. All of it goes when you choose Remove Library from This Device.

In every version, your tags, the types and games you chose for titles, and the files you downloaded stay. The demo
library needs no account and contacts no one.

## Your DriveThruRPG account

If you add a DriveThruRPG application key under Accounts, Scrollkeeper uses it to list the titles you bought on
DriveThruRPG and download them. The key is kept in the Keychain on your device and goes only to
api.drivethrurpg.com. Scrollkeeper also asks api.drivethrurpg.com for each product's public details. For Paizo's
books it searches Paizo's public store by the product's name, so they are sorted as if bought from Paizo; that
search sends Paizo the book's name, not your account. DriveThruRPG learns what any sign-in and download tells it,
under its own privacy policy; the developer sees none of it.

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
files go to the Trash; on an iPad and iPhone they are deleted for good.

## What stays on your device

- **Your library list, cover pictures, descriptions, tags and the types and games you chose for titles** are saved
  on your device, and so are the
  DriveThruRPG product details Scrollkeeper looked up, so a book taken off sale stays sorted.
- **The files you download** are saved on your device, in the folder you choose. They are never uploaded.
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

Sign out of your accounts before you delete the app: deleting it can leave your email address and password, or your
application key, in the Keychain. Deleting the app from an iPad deletes the rest. On a Mac, macOS keeps the app's saved data in the
Containers folder of your Library folder until you delete the folder named Scrollkeeper there, and your downloads
stay in the folder they were saved to.

## Network

Scrollkeeper contacts Paizo's servers, and DriveThruRPG's if you add a key (and the servers either store sends it
to for files and cover pictures), to sign in, read your library and download titles. It contacts no one else. Links you click, such as Paizo's Community
Use Policy, open in your browser, under the browser's and that website's own privacy policies.

## Other apps on your Mac

On the Mac, the downloads and the list of your titles are kept in a folder Scrollkeeper shares with the developer's
other apps (Pluck, Mapsmith, Pawn Shop, Field Guide and Turnkeeper), so they can open the titles you own. Those apps
can also ask Scrollkeeper to download a title. All of this stays on your Mac; each app's own policy covers what it
does.

## The disk image version

The version downloaded from GitHub can check GitHub for a newer release when it opens, if you leave that setting
on. The check sends GitHub the same request any web browser would; the developer sees nothing of it.

## Crash reports

If you choose to share analytics with app developers in your device's settings, Apple may send crash reports for
Scrollkeeper to the developer. These are governed by Apple's privacy policy and contain no personal data from the
app.

## Children

Scrollkeeper collects no data from anyone, including children.

## Changes and contact

Changes to this policy will be posted here, with a new effective date. Questions go to the
[issue tracker](https://github.com/scooper4711/scrollkeeper/issues).
