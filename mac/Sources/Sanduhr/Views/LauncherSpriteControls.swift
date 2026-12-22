import SwiftUI

/// Per button, Settings ▸ Launcher (spec §8): the Sprite picker (installed sprite packs, with None) and Behavior (Still,
/// Alive, Active). Behavior is off without a sprite, and Active is off for a pack that doesn't walk. The line under
/// them is the plan's, word for word.
struct LauncherSpriteControls: View {
    let model: LauncherSettingsModel
    let index: Int
    let button: LauncherButton
    /// Bumped when the installed packs change, so the picker lists them again.
    @State private var packsVersion = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                spritePicker
                behaviorPicker
            }
            if let note = model.spriteNote(index) {
                Text(note).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(note)
            }
            LauncherRunsAwayControls(model: model, index: index, button: button)
        }
        .id(packsVersion)
        .onReceive(NotificationCenter.default.publisher(for: .widgetPacksDidChange)) { _ in packsVersion += 1 }
    }

    private var spritePicker: some View {
        Picker("Sprite", selection: Binding(get: { button.sprite ?? "" },
                                            set: { model.setSprite(index, $0.isEmpty ? nil : $0) })) {
            Text("None").tag("")
            ForEach(model.spriteChoices, id: \.id) { Text($0.name).tag($0.id) }
            if let id = button.sprite, !model.spriteChoices.contains(where: { $0.id == id }) {
                Text("\(id) (not installed)").tag(id)
            }
        }
        .accessibilityLabel("Sprite for button \(index + 1)")
    }

    private var behaviorPicker: some View {
        Picker("Behavior", selection: Binding(get: { button.behavior }, set: { model.setBehavior(index, $0) })) {
            Text("Still").tag(LauncherBehavior.still)
            Text("Alive").tag(LauncherBehavior.alive)
            Text("Active").tag(LauncherBehavior.active).disabled(!model.canBeActive(index))
        }
        .pickerStyle(.segmented)
        .disabled(!model.canChooseBehavior(index))
        .accessibilityLabel("Behavior for button \(index + 1)")
    }
}

/// Runs away while you code (spec §7, §8): a switch that needs a sprite, its caption and the hooks line, and, while it
/// is on, the Catch difficulty slider (five steps, the step's name under it).
struct LauncherRunsAwayControls: View {
    let model: LauncherSettingsModel
    let index: Int
    let button: LauncherButton

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("Runs away while you code", isOn: Binding(get: { button.runsAway },
                                                             set: { model.setRunsAway(index, $0) }))
                .disabled(!model.canRunAway(index))
                .accessibilityLabel("Runs away while you code, button \(index + 1)")
            caption(LauncherSettingsModel.runsAwayCaption)
            if let hooks = model.hooksCaption { caption(hooks) }
            if model.showsCatchDifficulty(index) { slider }
        }
    }

    private var slider: some View {
        VStack(alignment: .leading, spacing: 2) {
            Slider(value: Binding(get: { Double(button.catchLevel) }, set: { model.setCatchLevel(index, Int($0.rounded())) }),
                   in: 1...Double(CatchDifficulty.all.count), step: 1) { Text("Catch difficulty") }
                .accessibilityLabel("Catch difficulty for button \(index + 1)")
                .accessibilityValue(model.catchName(index))
            Text(model.catchName(index)).font(.caption).foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(text)
    }
}
