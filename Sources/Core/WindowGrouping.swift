import Foundation

public nonisolated enum WindowGrouping {
    public static let defaultMultiWindowBundleIDs: [String] = ["com.google.Chrome"]

    public static func normalizedBundleIDs(_ bundleIDs: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for raw in bundleIDs {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
        }
        return result
    }

    /// Input is already filtered to eligible displays/spaces and ordered by MRU.
    /// Applications whose bundle ID is in `multiWindowBundleIDs` keep all of their windows.
    public static func onePerApplication(
        _ windows: [WindowItem],
        multiWindowBundleIDs: Set<String> = []
    ) -> [WindowItem] {
        var seen: Set<String> = []
        return windows.filter { window in
            if !window.bundleID.isEmpty, multiWindowBundleIDs.contains(window.bundleID) {
                return true
            }
            let key = window.bundleID.isEmpty ? "pid:\(window.pid)" : "bundle:\(window.bundleID)"
            return seen.insert(key).inserted
        }
    }
}
