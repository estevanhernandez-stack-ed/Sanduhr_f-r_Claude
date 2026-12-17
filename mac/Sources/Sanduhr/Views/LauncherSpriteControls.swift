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
