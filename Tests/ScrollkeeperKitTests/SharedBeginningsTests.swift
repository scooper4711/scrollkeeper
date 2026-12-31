import ScrollkeeperKit
@testable import ScrollkeeperUI
import Testing

struct SharedBeginningsTests {
    private func maps(_ count: Int) -> [String] {
        ["Cellar", "Harbor", "Mill", "Tower", "Bridge"].prefix(count).map { "Pathfinder Flip-Mat: Sample \($0)" }
    }

    private func parts(of title: String, among others: [String]) -> SharedBeginnings.Parts? {
        SharedBeginnings(titles: others + [title]).parts(of: title)
    }

    @Test func fiveTitlesShareABeginning() {
        let beginnings = SharedBeginnings(titles: maps(5))
        #expect(beginnings.parts(of: maps(5)[4]) == .init(beginning: "Pathfinder Flip-Mat", rest: "Sample Bridge"))
        #expect(maps(5).allSatisfy { beginnings.parts(of: $0) != nil })
    }

    @Test func fourTitlesAreTooFew() {
        let beginnings = SharedBeginnings(titles: maps(4))
        #expect(maps(4).allSatisfy { beginnings.parts(of: $0) == nil })
    }

    @Test func aNumberEndsTheBeginningAndStaysWithTheRest() {
        let titles = (1...5).map { "Pathfinder Adventure Path #\($0): Sample Part \($0) (Sample Saga \($0) of 6)" }
        #expect(SharedBeginnings(titles: titles).parts(of: titles[2])
            == .init(beginning: "Pathfinder Adventure Path", rest: "#3: Sample Part 3 (Sample Saga 3 of 6)"))
    }

    @Test func aNumberAndAColonCountTogether() {
        let numbered = (1...4).map { "Pathfinder Adventure Path #\($0): Sample Part" }
        #expect(parts(of: "Pathfinder Adventure Path: Sample Saga", among: numbered)?.rest == "Sample Saga")
    }

    @Test func aNumberSignLaterInTheRestStaysThere() {
        #expect(parts(of: "Pathfinder Flip-Mat: Sample Pack #2 Extra", among: maps(5))
            == .init(beginning: "Pathfinder Flip-Mat", rest: "Sample Pack #2 Extra"))
    }

    @Test func onlyTheFirstColonSplits() {
        #expect(parts(of: "Pathfinder Flip-Mat: Sample Ruins: Upper Floor", among: maps(5))?.rest
            == "Sample Ruins: Upper Floor")
    }

    @Test(arguments: ["Pathfinder Flip-Mat", "Pathfinder Flip-Mat:", "Pathfinder Flip-Mat: ", ": Sample", " #1", ""])
    func aTitleWithNothingOnOneSideStaysWhole(title: String) {
        #expect(parts(of: title, among: maps(5)) == nil)
    }

    @Test func aTitleFromTwoStoresCountsOnce() {
        let titles = maps(4) + [maps(4)[0], maps(4)[1].uppercased()]
        #expect(SharedBeginnings(titles: titles).parts(of: titles[0]) == nil)
    }

    @Test func caseAndSpacesMakeNoDifferenceAndAreKept() {
        #expect(parts(of: "PATHFINDER  Flip-Mat: Sample Cave", among: maps(4))
            == .init(beginning: "PATHFINDER  Flip-Mat", rest: "Sample Cave"))
    }

    @Test func aBeginningOfOtherWordsIsAnother() {
        #expect(parts(of: "Pathfinder Flip-Mat Classics: Sample Cave", among: maps(5)) == nil)
    }

    @MainActor @Test func theyAreWorkedOutOnlyWhenTheLibraryChanges() {
        let items = maps(5).map { LibraryTitle(id: $0, sku: $0, title: $0, editions: []) }
        let latest = LatestBeginnings()
        #expect(latest.beginnings(in: items).parts(of: items[0].title) != nil)
        _ = latest.beginnings(in: items)
        #expect(latest.count == 1)
        #expect(latest.beginnings(in: Array(items.dropLast())).parts(of: items[0].title) == nil)
        #expect(latest.count == 2)
    }

    /// The store makes a new array also when nothing in it has changed. Compared with an older one, all titles would be
    /// compared again each time the list is drawn.
    @MainActor @Test func theNewestArrayIsKeptAlsoWhenItIsEqual() {
        func library() -> [LibraryTitle] { maps(5).map { LibraryTitle(id: $0, sku: $0, title: $0, editions: []) } }
        let latest = LatestBeginnings()
        _ = latest.beginnings(in: library())
        let newest = library()
        _ = latest.beginnings(in: newest)
        #expect(latest.count == 1)
        #expect(latest.items.withUnsafeBufferPointer(\.baseAddress) == newest.withUnsafeBufferPointer(\.baseAddress))
    }
}
