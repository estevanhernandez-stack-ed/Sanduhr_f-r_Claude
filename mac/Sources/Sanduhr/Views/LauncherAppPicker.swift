import SwiftUI

/// The sheet that lists the apps on this Mac, with a search field over their names. The list comes from the live
/// resolver (a bounded walk of /Applications, /System/Applications and ~/Applications); tests pass their own.
struct LauncherAppPicker: View {
    let title: String
    var resolver: AppResolving = LaunchServicesResolver()
    let choose: (InstalledApp) -> Void
    @State private var apps: [InstalledApp] = []
    @State private var query = ""
    @State private var loading = true
    @Environment(\.dismiss) private var dismiss

    /// The apps whose name contains the words typed, any case; all of them for an empty query.
    static func filter(_ apps: [InstalledApp], query: String) -> [InstalledApp] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return apps }
        return apps.filter { $0.name.range(of: q, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            TextField("Search apps", text: $query).textFieldStyle(.roundedBorder)
                .accessibilityLabel("Search installed apps")
            list
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                    .accessibilityLabel("Cancel")
            }
        }
        .padding(16).frame(width: 380, height: 420)
        .task { await load() }
    }

    private var list: some View {
        List(Self.filter(apps, query: query), id: \.bundleID) { app in
            Button { choose(app) } label: {
                HStack {
                    Image(nsImage: LauncherApps.icon(for: app.url, pixels: 32)).resizable().frame(width: 20, height: 20)
                    Text(app.name)
                    Spacer()
                }
            }
            .buttonStyle(.plain).accessibilityLabel("Add \(app.name)")
        }
        .overlay { if loading { ProgressView().accessibilityLabel("Looking for apps") } else if apps.isEmpty { Text("No apps found.") } }
    }

    private func load() async {
        let found = await Task.detached { resolver.installedApps() }.value
        apps = found
        loading = false
    }
}
