extension LibraryStore {
    /// Whether what `file` holds can be changed. When it can't, the user is told why.
    func canChange(_ file: UserDataFile) -> Bool {
        guard unreadableFiles.contains(file) else { return true }
        showsUnreadableNotice = true
        return false
    }

    /// Sets the unreadable files aside under another name and begins empty ones. One that can't be renamed stays as
    /// it is, and the notice with it.
    public func startOver() async {
        for file in unreadableFiles where (try? await repository.setAside(file)) != nil {
            unreadableFiles.remove(file)
        }
        showsUnreadableNotice = !unreadableFiles.isEmpty
        importFinderTags()
    }
}
