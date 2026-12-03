import AppKit
import SwiftUI
import UniformTypeIdentifiers
import WindowSwitchCore

nonisolated struct SelectableApp: Identifiable, Hashable, Sendable {
    let bundleID: String
    let name: String
    let appURL: URL?
    let isRunning: Bool
    var id: String { bundleID }
}

nonisolated enum InstalledAppCatalog {
    static func displayName(for bundle: Bundle?, url: URL) -> String {
        let displayed = FileManager.default.displayName(atPath: url.path)
        let stripped = displayed.hasSuffix(".app") ? String(displayed.dropLast(4)) : displayed
        if !stripped.isEmpty { return stripped }
        if let name = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, !name.isEmpty {
            return name
        }
        if let name = bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String, !name.isEmpty {
            return name
        }
        return url.deletingPathExtension().lastPathComponent
    }

    static func scanInstalledApps(excluding ownBundleID: String?) -> [SelectableApp] {
        let manager = FileManager.default
        let roots = [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            manager.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true),
        ]
        var found: [String: SelectableApp] = [:]
        for root in roots {
            scan(directory: root, depth: 0, maxDepth: 1, excluding: ownBundleID, into: &found, manager: manager)
        }
        return Array(found.values)
    }

    private static func scan(
        directory: URL,
        depth: Int,
        maxDepth: Int,
        excluding ownBundleID: String?,
        into found: inout [String: SelectableApp],
        manager: FileManager
    ) {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .isHiddenKey]
        guard let entries = try? manager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles]
        ) else { return }
        for url in entries {
            if url.pathExtension.lowercased() == "app" {
                guard let bundle = Bundle(url: url),
                      let bundleID = bundle.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !bundleID.isEmpty,
                      bundleID != ownBundleID else { continue }
                if found[bundleID] == nil {
                    found[bundleID] = SelectableApp(
                        bundleID: bundleID,
                        name: displayName(for: bundle, url: url),
                        appURL: url,
                        isRunning: false
                    )
                }
            } else if depth < maxDepth {
                let values = try? url.resourceValues(forKeys: Set(keys))
                if values?.isDirectory == true, values?.isPackage != true {
                    scan(directory: url, depth: depth + 1, maxDepth: maxDepth, excluding: ownBundleID, into: &found, manager: manager)
                }
            }
        }
    }
}

struct MultiWindowAppsSheet: View {
    private enum AppFilter: String, CaseIterable, Identifiable {
        case all = "All"
        case running = "Running"
        case selected = "Selected"
        var id: String { rawValue }
    }

    @Bindable var preferences: Preferences
    @Environment(\.dismiss) private var dismiss
    @State private var apps: [SelectableApp] = []
    @State private var initialSelected: Set<String> = []
    @State private var search = ""
    @State private var filter: AppFilter = .all
    @State private var loadingInstalled = false
    @State private var iconCache: [String: NSImage] = [:]

    private var filteredApps: [SelectableApp] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let selected = preferences.multiWindowBundleIDs
        return apps.filter { app in
            switch filter {
            case .all: break
            case .running: if !app.isRunning { return false }
            case .selected: if !selected.contains(app.bundleID) { return false }
            }
            guard !query.isEmpty else { return true }
            return app.name.localizedCaseInsensitiveContains(query)
                || app.bundleID.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Multi-Window Apps").font(.headline)
                Text("Selected apps show all of their windows in the recent window list and quick tap, even when one window per app is enabled.")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search apps or bundle ID…", text: $search)
                        .textFieldStyle(.plain)
                    if !search.isEmpty {
                        Button {
                            search = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(.background, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator, lineWidth: 0.75))

                Picker("", selection: $filter) {
                    ForEach(AppFilter.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 195)
            }

            Group {
                if filteredApps.isEmpty {
                    VStack(spacing: 6) {
                        Spacer()
                        Text(emptyMessage)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.background, in: RoundedRectangle(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator, lineWidth: 0.75))
                } else {
                    List(filteredApps) { app in
                        let isSelected = binding(for: app.bundleID)
                        // The checkbox sits in the row's HStack rather than wrapping the label, so it is
                        // centered against the two-line text and icon instead of the first text baseline.
                        HStack(alignment: .center, spacing: 8) {
                            Toggle(app.name, isOn: isSelected)
                                .toggleStyle(.checkbox)
                                .labelsHidden()
                            Image(nsImage: icon(for: app))
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 20, height: 20)
                            VStack(alignment: .leading, spacing: 1) {
                                HStack(alignment: .center, spacing: 6) {
                                    Text(app.name).lineLimit(1)
                                    if app.isRunning {
                                        Text("Running")
                                            .font(.system(size: 10))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1)
                                            .background(.quaternary, in: Capsule())
                                    }
                                }
                                Text(app.bundleID)
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .onTapGesture { isSelected.wrappedValue.toggle() }
                    }
                    .listStyle(.bordered(alternatesRowBackgrounds: true))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 8) {
                Button("Add App…") { addApplications() }
                Button("Reset") {
                    preferences.multiWindowApps = WindowGrouping.defaultMultiWindowBundleIDs
                    initialSelected = Set(WindowGrouping.defaultMultiWindowBundleIDs)
                    apps = sortApps(apps, initialSelected: initialSelected)
                }
                .disabled(preferences.multiWindowBundleIDs == Set(WindowGrouping.defaultMultiWindowBundleIDs))
                Spacer()
                if loadingInstalled {
                    ProgressView().controlSize(.small)
                }
                Text("\(preferences.multiWindowBundleIDs.count) selected")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .font(.system(size: 12))
        .controlSize(.small)
        .frame(width: 500, height: 420)
        .task { await loadApps() }
    }

    private var emptyMessage: String {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty { return "No apps matching \"\(query)\"." }
        switch filter {
        case .all: return "No applications found."
        case .running: return "No running applications found."
        case .selected: return "No multi-window apps selected."
        }
    }

    private func binding(for bundleID: String) -> Binding<Bool> {
        Binding(
            get: { preferences.isMultiWindowApp(bundleID) },
            set: { preferences.setMultiWindowApp(bundleID, enabled: $0) }
        )
    }

    private func icon(for app: SelectableApp) -> NSImage {
        if let cached = iconCache[app.bundleID] { return cached }
        let resolved: NSImage
        if let url = app.appURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleID) {
            resolved = NSWorkspace.shared.icon(forFile: url.path)
        } else if let runningIcon = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == app.bundleID })?.icon {
            resolved = runningIcon
        } else {
            resolved = NSWorkspace.shared.icon(for: .application)
        }
        return resolved
    }

    private func loadApps() async {
        let ownBundleID = Bundle.main.bundleIdentifier
        let selected = preferences.multiWindowBundleIDs
        initialSelected = selected
        let immediate = collectRunningAndSelected(selected: selected, ownBundleID: ownBundleID)
        apps = sortApps(immediate, initialSelected: selected)
        warmIcons(for: apps)

        loadingInstalled = true
        let installed = await Task.detached(priority: .userInitiated) {
            InstalledAppCatalog.scanInstalledApps(excluding: ownBundleID)
        }.value
        loadingInstalled = false

        var merged: [String: SelectableApp] = [:]
        for app in installed { merged[app.bundleID] = app }
        for app in apps { merged[app.bundleID] = app }
        let sorted = sortApps(Array(merged.values), initialSelected: initialSelected)
        apps = sorted
        warmIcons(for: sorted)
    }

    private func warmIcons(for items: [SelectableApp]) {
        for app in items where iconCache[app.bundleID] == nil {
            iconCache[app.bundleID] = icon(for: app)
        }
    }

    private func collectRunningAndSelected(selected: Set<String>, ownBundleID: String?) -> [SelectableApp] {
        var map: [String: SelectableApp] = [:]
        for running in NSWorkspace.shared.runningApplications {
            guard running.activationPolicy == .regular,
                  let bundleID = running.bundleIdentifier,
                  !bundleID.isEmpty,
                  bundleID != ownBundleID else { continue }
            let url = running.bundleURL ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            let name = running.localizedName ?? url.map { InstalledAppCatalog.displayName(for: Bundle(url: $0), url: $0) } ?? bundleID
            map[bundleID] = SelectableApp(bundleID: bundleID, name: name, appURL: url, isRunning: true)
        }
        for bundleID in selected where map[bundleID] == nil {
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            let name = url.map { InstalledAppCatalog.displayName(for: Bundle(url: $0), url: $0) } ?? fallbackName(for: bundleID)
            map[bundleID] = SelectableApp(bundleID: bundleID, name: name, appURL: url, isRunning: false)
        }
        return Array(map.values)
    }

    private func fallbackName(for bundleID: String) -> String {
        if bundleID == "com.google.Chrome" { return "Google Chrome" }
        return bundleID.split(separator: ".").last.map(String.init) ?? bundleID
    }

    private func sortApps(_ items: [SelectableApp], initialSelected: Set<String>) -> [SelectableApp] {
        items.sorted { lhs, rhs in
            let lhsRank = initialSelected.contains(lhs.bundleID) ? 0 : (lhs.isRunning ? 1 : 2)
            let rhsRank = initialSelected.contains(rhs.bundleID) ? 0 : (rhs.isRunning ? 1 : 2)
            if lhsRank != rhsRank { return lhsRank < rhsRank }
            let comparison = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            if comparison != .orderedSame { return comparison == .orderedAscending }
            return lhs.bundleID < rhs.bundleID
        }
    }

    private func addApplications() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        let ownBundleID = Bundle.main.bundleIdentifier
        var changed = false
        for url in panel.urls {
            guard let bundle = Bundle(url: url),
                  let bundleID = bundle.bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !bundleID.isEmpty,
                  bundleID != ownBundleID else { continue }
            preferences.setMultiWindowApp(bundleID, enabled: true)
            initialSelected.insert(bundleID)
            if !apps.contains(where: { $0.bundleID == bundleID }) {
                let name = InstalledAppCatalog.displayName(for: bundle, url: url)
                let isRunning = NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleID }
                let added = SelectableApp(bundleID: bundleID, name: name, appURL: url, isRunning: isRunning)
                apps.append(added)
                iconCache[bundleID] = icon(for: added)
                changed = true
            }
        }
        if changed {
            apps = sortApps(apps, initialSelected: initialSelected)
        }
    }
}
