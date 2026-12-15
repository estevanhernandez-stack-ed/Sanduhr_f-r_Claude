import SwiftUI

/// The sheet that adds a link: an https address and an optional label. A refusal shows the link rule's reason and
/// leaves the sheet open.
struct LauncherLinkSheet: View {
    let model: LauncherSettingsModel
    @State private var link = ""
    @State private var label = ""
    @State private var problem: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Add a link").font(.headline)
            TextField("https://", text: $link).textFieldStyle(.roundedBorder)
                .accessibilityLabel("Link address, https only")
            TextField("Label (optional)", text: $label).textFieldStyle(.roundedBorder)
                .accessibilityLabel("Label for the link, 24 characters at most")
            if let problem { Text(problem).font(.caption).foregroundStyle(.orange).accessibilityLabel(problem) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityLabel("Cancel")
                Button("Add") { add() }.keyboardShortcut(.defaultAction).accessibilityLabel("Add the link")
            }
        }
        .padding(16).frame(width: 380)
    }

    private func add() {
        if let why = LauncherTarget.validateLink(link.trimmingCharacters(in: .whitespacesAndNewlines)) { problem = why; return }
        if model.add(link: link, label: label) { dismiss() } else { problem = model.status }
    }
}
