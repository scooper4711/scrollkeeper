import AppNotices
import Foundation

extension AboutInfo {
    // Literal URLs that are known to parse.
    // swiftlint:disable force_unwrapping
    static let scrollkeeper = AboutInfo(
        appName: "Scrollkeeper",
        tagline: "An unofficial library manager for your Paizo purchases.",
        credits: [contentCredit, "ZIPFoundation, under the MIT License, unpacks zip archives."],
        contactURL: URL(string: "https://github.com/scooper4711/scrollkeeper/issues")!,
        licenses: [LicenseText(title: "ZIPFoundation", text: zipFoundationLicense)],
        privacyURL: URL(string: "https://github.com/scooper4711/scrollkeeper/blob/main/PRIVACY.md")!
    )
    #if !APP_STORE
    /// Donations are optional; nothing in the app depends on them. The App Store build leaves the link out:
    /// Apple restricts links to outside payment pages (guideline 3.1.1).
    static let donationURL = URL(string: "https://ko-fi.com/coop207627")!
    #endif
    // swiftlint:enable force_unwrapping

    /// Shown with every description, which is Paizo's text exactly as the store publishes it.
    static let contentCredit = "Cover image and description © Paizo Inc., as published on store.paizo.com."

    /// The license requires its notice to travel with every copy of the app, so the text is part of the app itself.
    private static let zipFoundationLicense = """
    MIT License

    Copyright (c) 2017-2025 Thomas Zoechling (https://www.peakstep.com)

    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
    """
}
