/// What goes with the library when it is removed from this device, each only when the user chose it.
public struct AlsoRemoved: Sendable {
    /// The tags, and the types and games chosen for titles.
    public var userData = false
    public var downloads = false

    public init(userData: Bool = false, downloads: Bool = false) {
        self.userData = userData
        self.downloads = downloads
    }
}
