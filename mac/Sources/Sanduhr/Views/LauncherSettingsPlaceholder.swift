import SwiftUI

/// Settings, Launcher until its page lands (item 5 replaces this file with the real page). It gives the Launcher
/// piece's click on a button with no Mac app, and its two-finger "Launcher Settings…", a page to open at.
struct LauncherSettingsPlaceholder: View {
    /// The button the page was opened at, nil for the top.
    var button: Int?

    var body: some View {
        Form {
            Section("Launcher") {
                Text("Buttons that open your apps and links from the desktop.")
                    .font(.caption).foregroundStyle(.secondary)
                if let button {
                    Text("Button \(button + 1)").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }
}
