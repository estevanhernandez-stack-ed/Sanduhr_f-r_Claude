import AppKit
import SwiftUI

/// Settings, Privacy: streamer mode's switch, what it covers and cannot hide, Show the real name (each
/// hidden name with its codename, a checkbox and Rename…) and Shuffle codenames…. Windows' page, with
/// the Mac's words. Each section is its own view so no body is large; the list and the rename box
/// are `PrivacyPageModel`'s, so a test reads what they show without drawing them.
struct PrivacySettings: View {
    @State private var model = PrivacyPageModel()
    @ObservedObject private var streamer = StreamerMode.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                PrivacySwitchSection(model: model, on: streamer.isOn)
                    .settingsAnchor(SettingsAnchor.streamer)
                PrivacyCannotHideSection()
                    .settingsAnchor(SettingsAnchor.cannotHide)
                PrivacyRealNameSection(model: model, on: streamer.isOn)
                    .settingsAnchor(SettingsAnchor.showRealName)
                PrivacyShuffleSection(model: model)
                    .settingsAnchor(SettingsAnchor.shuffle)
                PrivacyNetworkView()
                    .settingsAnchor(SettingsAnchor.network)
                PrivacyAgentsView()
                    .settingsAnchor(SettingsAnchor.agentsCanChange)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .padding(20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { model.reload() }
        // A switch from a menu, a shuffle or a rename from anywhere builds the list again.
        .onChange(of: streamer.isOn) { _, _ in model.reload() }
        .onChange(of: streamer.revision) { _, _ in model.reload() }
    }
}

/// A caption under a control.
private struct PrivacyCaption: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct PrivacySwitchSection: View {
    var model: PrivacyPageModel
    let on: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(PrivacyCopy.pageTitle).font(.headline)
            Toggle(PrivacyCopy.switchTitle, isOn: Binding(get: { on }, set: { model.setOn($0) }))
                .toggleStyle(.switch)
            PrivacyCaption(PrivacyCopy.switchCaption)
        }
    }
}

private struct PrivacyCannotHideSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(PrivacyCopy.cannotHideTitle).font(.headline)
            ForEach(PrivacyCopy.cannotHide, id: \.self) { line in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("•").foregroundStyle(.secondary).accessibilityHidden(true)
                    Text(line)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

// MARK: Show the real name

private struct PrivacyRealNameSection: View {
    var model: PrivacyPageModel
    let on: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(PrivacyCopy.showRealNameTitle).font(.headline)
            PrivacyCaption(PrivacyCopy.listCaption(on: on))
            if model.rows.isEmpty {
                PrivacyCaption(PrivacyCopy.listEmpty)
            } else {
                ForEach(model.rows) { row in
                    PrivacyRowView(row: row, model: model)
                }
            }
        }
    }
}

/// One name: its heading when it starts a category, then the codename, the checkbox and Rename….
private struct PrivacyRowView: View {
    let row: PrivacyRow
    var model: PrivacyPageModel
    @State private var editing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if row.startsCategory {
                Text(row.categoryTitle)
                    .font(.subheadline.weight(.semibold))
                    .padding(.top, 8)
                    .accessibilityAddTraits(.isHeader)
            }
            HStack(spacing: 8) {
                Toggle(isOn: Binding(get: { row.shown }, set: { model.setShown(row, $0) })) {
                    Text(PrivacyCopy.showRealNameOnStream)
                }
                .labelsHidden()
                .accessibilityLabel(row.accessibilityName)
                Text(row.text).lineLimit(1).truncationMode(.middle)
                if row.chosen {
                    Text(PrivacyCopy.namedByYou).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                if !editing {
                    Button(PrivacyCopy.renameButton) { editing = true }
                        .accessibilityLabel(row.renameName)
                }
            }
            if editing {
                PrivacyRenameBox(row: row, model: model) { editing = false }
            }
        }
    }
}

/// Rename…'s box under its row: a field, Save and Cancel, and the reason a name was refused as a line.
private struct PrivacyRenameBox: View {
    let row: PrivacyRow
    var model: PrivacyPageModel
    var close: () -> Void
    @State private var draft = ""
    @State private var refusal = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TextField(PrivacyCopy.renameField, text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
                    .onSubmit(save)
                Button(PrivacyCopy.renameSave, action: save)
                    .keyboardShortcut(.defaultAction)
                Button(PrivacyCopy.renameCancel) { close() }
                    .keyboardShortcut(.cancelAction)
            }
            if !refusal.isEmpty {
                Text(refusal)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(refusal)
            }
            PrivacyCaption(PrivacyCopy.renameCaption)
        }
        .padding(.leading, 28)
        .onAppear { draft = row.codename }
    }

    private func save() {
        switch model.rename(row, draft: draft) {
        case .saved, .unchanged: close()
        case .refused(let line):
            // The same refusal twice is said twice.
            refusal = ""
            refusal = line
        }
    }
}

// MARK: Shuffle

private struct PrivacyShuffleSection: View {
    @Bindable var model: PrivacyPageModel
    @State private var done = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button(PrivacyCopy.shuffleButton) { model.askShuffle() }
            PrivacyCaption(PrivacyCopy.shuffleCaption)
            if done {
                Text(PrivacyCopy.shuffleDone).font(.caption).foregroundStyle(.secondary)
            }
        }
        .confirmationDialog(PrivacyCopy.shuffleQuestion, isPresented: $model.confirmingShuffle, titleVisibility: .visible) {
            Button(PrivacyCopy.shuffleConfirm) { model.confirmShuffle() }
            Button(PrivacyCopy.shuffleCancel, role: .cancel) { model.cancelShuffle() }
        } message: {
            Text(PrivacyCopy.shuffleDetail)
        }
        .onChange(of: model.shuffleDone) { _, _ in
            done = true
            NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                                 userInfo: [.announcement: PrivacyCopy.shuffleDone])
        }
    }
}

// MARK: What leaves this Mac

private struct PrivacyNetworkView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(PrivacyNetworkSection.title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(PrivacyNetworkSection.lines) { line in
                PrivacyNetworkRowView(line: line)
            }
            Text(PrivacyNetworkSection.nothingElse)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            PrivacyCaption(PrivacyNetworkSection.signInNote)
            PrivacyCaption(PrivacyNetworkSection.yourBrowserNote)
            // network: your-browser (the privacy policy)
            Link(PrivacyNetworkSection.policyTitle, destination: PrivacyNetworkSection.policyURL)
                .font(.caption)
        }
    }
}

/// One destination: its name, hosts, when, what it carries, how to stop it, and the link that opens that Settings page.
private struct PrivacyNetworkRowView: View {
    let line: PrivacyNetworkSection.Line

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(line.destination)
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            hosts
            labeled(PrivacyNetworkSection.whenLabel, line.when)
            labeled(PrivacyNetworkSection.carriesLabel, line.carries)
            labeled(PrivacyNetworkSection.offLabel, line.off)
            Button(line.linkTitle) {
                SettingsWindowController.shared.show(line.section, anchor: line.anchor)
            }
            .accessibilityLabel(line.linkName)
            .padding(.top, 2)
        }
        .padding(.top, 8)
    }

    @ViewBuilder private var hosts: some View {
        if line.hostsAreNames {
            Text(line.hosts)
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            PrivacyCaption(line.hosts)
        }
    }

    private func labeled(_ label: String, _ text: String) -> some View {
        (Text(label).fontWeight(.semibold) + Text(" ") + Text(text))
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: What agents can change

private struct PrivacyAgentsView: View {
    @State private var lines = PrivacyAgentsSection.lines()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(PrivacyAgentsSection.title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            PrivacyCaption(PrivacyAgentsSection.intro)
            ForEach(lines) { line in
                PrivacyAgentRowView(line: line)
            }
        }
        // Each visit reads the switches again, and a switch changed while the page is open updates its row.
        .onAppear { lines = PrivacyAgentsSection.lines() }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in
            let fresh = PrivacyAgentsSection.lines()
            if fresh != lines { lines = fresh }
        }
    }
}

/// One row of tools: its name, its state, what decides it, the tools, and the link to where it is decided.
private struct PrivacyAgentRowView: View {
    let line: PrivacyAgentsSection.Line

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(line.name)
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text(line.state)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            PrivacyCaption(line.caption)
            (Text(PrivacyAgentsSection.toolsLabel).fontWeight(.semibold) + Text(" ") + Text(line.tools).font(.caption.monospaced()))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(line.linkTitle) {
                SettingsWindowController.shared.show(line.section, anchor: line.anchor)
            }
            .accessibilityLabel(line.linkName)
            .padding(.top, 2)
        }
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
    }
}
