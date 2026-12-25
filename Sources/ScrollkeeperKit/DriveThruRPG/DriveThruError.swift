import Foundation

/// Failures talking to DriveThruRPG. Each case names the operation that failed and why.
public enum DriveThruError: Error, Equatable, LocalizedError {
    case credentialsMissing
    case signInRejected
    /// DriveThruRPG refused the kept key, now or earlier. It isn't sent again until the user enters one (#190).
    case keptKeyRefused
    /// The kept key was tried as often as it may be, and DriveThruRPG neither took nor refused it. Perhaps the device
    /// was only offline, so this blames nobody.
    case signInUnanswered
    case http(operation: String, status: Int)
    case unexpectedResponse(operation: String)
    /// DriveThruRPG kept asking to slow down (429) or was unavailable (503) after the retries.
    case busy(operation: String)
    /// The file was still being prepared when Scrollkeeper stopped waiting for it.
    case downloadNotReady(name: String)
    case fileUnavailable(name: String)

    public var errorDescription: String? {
        switch self {
        case .credentialsMissing:
            "Signing in failed: no DriveThruRPG account is set up. Add your application key in Settings."
        case .signInRejected:
            "Signing in failed: DriveThruRPG did not accept the application key."
        case .keptKeyRefused:
            "Signing in failed: DriveThruRPG did not accept the application key. Enter a new one under Accounts."
        case .signInUnanswered:
            "Scrollkeeper couldn't sign in to DriveThruRPG. Try again. If it keeps failing, enter a new application "
                + "key under Accounts."
        case let .http(operation, status) where status >= 500:
            "\(operation) failed: DriveThruRPG's website is not working right now (status \(status)). Try again later."
        case let .http(operation, status):
            "\(operation) failed: DriveThruRPG answered with status \(status)."
        case let .unexpectedResponse(operation):
            "\(operation) failed: DriveThruRPG's answer was not in the expected form."
        case let .busy(operation):
            "\(operation) failed: DriveThruRPG is busy. Try again in a few minutes."
        case let .downloadNotReady(name):
            "Downloading \(name) failed: DriveThruRPG took too long to prepare the file. Try again later."
        case let .fileUnavailable(name):
            "Downloading failed: DriveThruRPG has no file attached to \(name)."
        }
    }
}

extension HTTPResponse {
    /// Returns the response, or throws a `DriveThruError` when the status is not a success.
    func validatedByDriveThru(operation: String) throws -> HTTPResponse {
        guard isSuccess else { throw DriveThruError.http(operation: operation, status: statusCode) }
        return self
    }
}
