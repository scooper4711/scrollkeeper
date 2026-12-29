import Foundation

/// Failures talking to Paizo. Each case names the operation that failed and why.
public enum PaizoError: Error, Equatable, LocalizedError {
    case credentialsMissing
    case signInRejected
    /// Paizo refused the kept password, now or earlier. It isn't sent again until the user signs in (#189).
    case keptPasswordRefused
    /// The kept password was sent as often as it may be, and no answer came back.
    case signInUnanswered
    /// Paizo answered the sign-in with 403, as it does to some VPNs: it says nothing about the password (#221).
    case turnedAway
    case http(operation: String, status: Int)
    case unexpectedResponse(operation: String)
    case tokenExpired
    case downloadRefused(reason: String)
    case fileUnavailable(name: String)

    public var errorDescription: String? {
        switch self {
        case .credentialsMissing:
            "Signing in failed: no Paizo account is set up. Add your account in Settings."
        case .signInRejected:
            "Signing in failed: Paizo did not accept the email and password."
        case .keptPasswordRefused:
            "Signing in failed: Paizo did not accept the email and password. Update your password under Accounts."
        case .signInUnanswered:
            "Signing in failed: Paizo did not answer. Try again later."
        case .turnedAway:
            "Paizo turned this connection away (status 403). It doesn't mean that your password is wrong. If you use "
                + "a VPN, turn it off and try again, or try again later."
        case let .http(operation, status):
            "\(operation) failed: Paizo answered with status \(status)."
        case let .unexpectedResponse(operation):
            "\(operation) failed: Paizo's answer was not in the expected form."
        case .tokenExpired:
            "Loading the library failed: the Paizo session expired and could not be renewed."
        case let .downloadRefused(reason):
            "Requesting the download failed: \(reason)"
        case let .fileUnavailable(name):
            "Downloading failed: Paizo has no file attached to \(name)."
        }
    }
}
