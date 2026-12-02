import Foundation
import Testing
@testable import WindowSwitchCore

@Suite struct WindowGroupingTests {
    private func window(_ id: String, app: String, pid: Int32 = 1) -> WindowItem {
        WindowItem(id: id, windowID: UInt32(id), pid: pid, appName: "App", bundleID: app, title: "Window", frame: .zero)
    }
    @Test func keepsTheMostRecentWindowAndAppOrder() {
        let windows = [window("1", app: "feishu"), window("2", app: "chrome", pid: 2), window("3", app: "feishu"), window("4", app: "terminal", pid: 3)]
        #expect(WindowGrouping.onePerApplication(windows).map(\.id) == ["1", "2", "4"])
    }
    @Test func groupsSeparateInstancesOfTheSameApp() {
        #expect(WindowGrouping.onePerApplication([window("1", app: "feishu"), window("2", app: "feishu", pid: 2)]).count == 1)
    }
    @Test func appsWithoutBundleIDsUseProcessIdentity() {
        let windows = [window("1", app: ""), window("2", app: "", pid: 2), window("3", app: "")]
        #expect(WindowGrouping.onePerApplication(windows, multiWindowBundleIDs: ["com.google.Chrome"]).map(\.id) == ["1", "2"])
    }
    @Test func defaultMultiWindowListContainsChromeOnly() {
        #expect(WindowGrouping.defaultMultiWindowBundleIDs == ["com.google.Chrome"])
    }
    @Test func keepsAllWindowsForConfiguredMultiWindowAppsInMRUOrder() {
        let windows = [
            window("1", app: "com.apple.Terminal", pid: 1),
            window("2", app: "com.google.Chrome", pid: 2),
            window("3", app: "com.apple.Terminal", pid: 1),
            window("4", app: "com.google.Chrome", pid: 2),
            window("5", app: "com.apple.finder", pid: 3),
            window("6", app: "com.google.Chrome", pid: 4),
            window("7", app: "com.apple.finder", pid: 3),
        ]
        let grouped = WindowGrouping.onePerApplication(windows, multiWindowBundleIDs: Set(WindowGrouping.defaultMultiWindowBundleIDs))
        #expect(grouped.map(\.id) == ["1", "2", "4", "5", "6"])
    }
    @Test func supportsMultipleConfiguredMultiWindowApps() {
        let windows = [
            window("1", app: "com.google.Chrome", pid: 1),
            window("2", app: "com.microsoft.VSCode", pid: 2),
            window("3", app: "com.google.Chrome", pid: 1),
            window("4", app: "com.apple.Safari", pid: 3),
            window("5", app: "com.microsoft.VSCode", pid: 2),
            window("6", app: "com.apple.Safari", pid: 3),
        ]
        let grouped = WindowGrouping.onePerApplication(windows, multiWindowBundleIDs: ["com.google.Chrome", "com.microsoft.VSCode"])
        #expect(grouped.map(\.id) == ["1", "2", "3", "4", "5"])
    }
    @Test func normalizesBundleIDsByTrimmingAndDeduplicating() {
        let normalized = WindowGrouping.normalizedBundleIDs([" com.google.Chrome ", "", "  ", "com.apple.Safari", "com.google.Chrome"])
        #expect(normalized == ["com.google.Chrome", "com.apple.Safari"])
    }
}
