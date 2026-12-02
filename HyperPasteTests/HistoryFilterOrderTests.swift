import Foundation
import Testing
@testable import HyperPaste

@Suite("HistoryFilterOrder")
struct HistoryFilterOrderTests {
    @Test("an empty stored value gives the default order")
    func emptyIsDefault() {
        #expect(HistoryFilterOrder.filters(from: "") == HistoryFilter.allCases)
    }

    @Test("a stored order is followed, with All first")
    func followsStoredOrder() {
        let stored = "pinned,code,text,link,image,color,files"
        #expect(HistoryFilterOrder.filters(from: stored) == [.all, .pinned, .code, .text, .link, .image, .color, .files])
    }

    @Test("tabs missing from the stored value are added at the end in default order")
    func missingTabsAppended() {
        #expect(HistoryFilterOrder.filters(from: "files,pinned") == [.all, .files, .pinned, .text, .code, .link, .image, .color])
    }

    @Test("unknown, repeated, and All entries are ignored")
    func ignoresBadEntries() {
        #expect(HistoryFilterOrder.filters(from: "all,code,bogus,code,,text") == [.all, .code, .text, .link, .image, .color, .files, .pinned])
    }

    @Test("the default order is stored as an empty value")
    func defaultStoredAsEmpty() {
        #expect(HistoryFilterOrder.storedValue(for: HistoryFilterOrder.defaultMovableFilters).isEmpty)
    }

    @Test("a custom order round-trips through its stored value")
    func roundTrips() {
        let custom: [HistoryFilter] = [.pinned, .image, .text, .code, .link, .color, .files]
        let stored = HistoryFilterOrder.storedValue(for: custom)

        #expect(stored == "pinned,image,text,code,link,color,files")
        #expect(HistoryFilterOrder.movableFilters(from: stored) == custom)
    }
}
