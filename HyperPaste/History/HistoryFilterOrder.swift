import Foundation

/// The user's order for the history panel's tabs, set in Settings › Tabs.
///
/// Stored as comma-separated raw values so SwiftUI views can bind to it
/// with `@AppStorage` and update live. An empty value means the default
/// order. All is always the first tab and is not stored.
enum HistoryFilterOrder {
    static let userDefaultsKey = "historyFilterOrder"

    /// The tabs that can be reordered, in their default order.
    static let defaultMovableFilters = HistoryFilter.allCases.filter { $0 != .all }

    /// Every tab in display order: All, then the stored order. Unknown or
    /// repeated entries are ignored and tabs missing from the stored value
    /// (such as ones added in a later version) keep their default place at
    /// the end, so no tab can disappear.
    static func filters(from storedValue: String) -> [HistoryFilter] {
        [.all] + movableFilters(from: storedValue)
    }

    static func movableFilters(from storedValue: String) -> [HistoryFilter] {
        var ordered: [HistoryFilter] = []
        for rawValue in storedValue.split(separator: ",") {
            guard let filter = HistoryFilter(rawValue: String(rawValue)),
                  filter != .all,
                  !ordered.contains(filter)
            else { continue }
            ordered.append(filter)
        }
        return ordered + defaultMovableFilters.filter { !ordered.contains($0) }
    }

    /// The value to store for `movableFilters`; empty for the default order.
    static func storedValue(for movableFilters: [HistoryFilter]) -> String {
        let filters = movableFilters.filter { $0 != .all }
        guard filters != defaultMovableFilters else { return "" }
        return filters.map(\.rawValue).joined(separator: ",")
    }
}
