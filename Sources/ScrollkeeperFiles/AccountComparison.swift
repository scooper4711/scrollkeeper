/// Decides from a full listing whether it is the account's whose titles are known, for a store that doesn't say
/// (DriveThruRPG): one package in common proves it. Pages that prove nothing are held back, so that a listing that is
/// cut off never mixes two accounts' titles.
public struct AccountComparison<Page: Sendable>: Sendable {
    private let known: Set<String>
    private var isSameAccount: Bool
    private var held: [Page] = []

    public init(known: Set<String>) {
        self.known = known
        isSameAccount = known.isEmpty
    }

    /// The pages to take over now, given the next page and the packages on it. None while nothing is proven.
    public mutating func take(_ page: Page, listing packages: [String]) -> [Page] {
        if !isSameAccount, known.isDisjoint(with: packages) {
            held.append(page)
            return []
        }
        isSameAccount = true
        defer { held = [] }
        return held + [page]
    }

    /// After the listing's end: the pages of another account, or nil when it is the same one's.
    public var otherAccountsPages: [Page]? { isSameAccount ? nil : held }
}
