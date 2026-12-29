import Foundation

/// What to tell the user when talking to a store fails: one message for each kind of failure, so none of them
/// ends as an empty library or a spinner that never stops.
public enum FailureMessage {
    /// The message for `error` from `source`, as Settings and the library show it.
    public static func text(for error: Error, from source: LibrarySource = .paizo) -> String {
        if isSiteChange(error) {
            return siteChanged
        }
        if let urlError = error as? URLError {
            return text(for: urlError, from: source)
        }
        if case let PaizoError.http(operation, status) = error, status >= 500 {
            return "\(operation) failed: Paizo's website is not working right now (status \(status)). Try again later."
        }
        return error.localizedDescription
    }

    /// True when what the user can do about it is under Accounts.
    static func leadsToAccounts(_ error: Error) -> Bool {
        switch error {
        case PaizoError.keptPasswordRefused, PaizoError.credentialsMissing, DriveThruError.keptKeyRefused,
             DriveThruError.signInRejected, DriveThruError.signInUnanswered, DriveThruError.credentialsMissing: true
        default: false
        }
    }

    /// True when the same request may well succeed later. A refused or missing account needs the user first.
    static func isWorthAnotherTry(_ error: Error) -> Bool {
        !leadsToAccounts(error) || error as? DriveThruError == .signInUnanswered
    }

    /// True when Paizo's pages or answers no longer look the way Scrollkeeper reads them.
    public static func isSiteChange(_ error: Error) -> Bool {
        switch error {
        case is PayloadError, PaizoError.unexpectedResponse:
            true
        case let PaizoError.http(_, status):
            status == 404 || status == 410
        default:
            false
        }
    }

    /// Says to try again first, since one unreadable answer is more often a passing hiccup than a change, and
    /// where to find a version that follows a change that lasts.
    public static let siteChanged = "Scrollkeeper couldn't read Paizo's answer. Paizo's website sometimes stumbles "
        + "for a moment, so try again in a few minutes. If it keeps happening, Paizo's website may have changed: "
        + "check the App Store for an update of Scrollkeeper."

    private static func text(for error: URLError, from source: LibrarySource) -> String {
        switch error.code {
        case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
            "You are not connected to the internet. Connect and try again."
        case .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            "\(source.label)'s website did not answer. Check your connection, or try again later."
        default:
            error.localizedDescription
        }
    }
}
