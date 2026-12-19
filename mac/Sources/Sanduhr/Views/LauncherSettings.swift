import AppKit
import Observation
import SwiftUI
import UniformTypeIdentifiers

/// The state behind Settings, Launcher (spec §8, part 1): the buttons the Desk draws, each change saved at once
/// through `LauncherStore`. Adding the first button places the piece at its first free corner and says where. A
/// refusal sets `status` and changes nothing. Sprite and Behavior (part 2) and Runs away and Catch difficulty
/// (part 3) are here.
@Observable
final class LauncherSettingsModel {
    /// The sentence under the buttons: a refusal, or where the piece was placed. Nil when there is nothing to say.
    var status: String?
    /// Claude Code's hooks are installed (Settings ▸ Claude Code). Read once when the page appears (`refreshHooks`),
    /// never per frame: the check reads a few small files.
    private(set) var hooksInstalled = true

    @ObservationIgnored private let store: LauncherStore
    @ObservationIgnored private let defaults: DefaultsStore
    @ObservationIgnored private let images: LauncherImages
    @ObservationIgnored private let resolver: AppResolving
    @ObservationIgnored private let roots: [URL]
    /// The stored images the saved designs still name.
    @ObservationIgnored private let designImages: () -> Set<String>
    /// The installed sprite packs and their sprite.json (the picker, and what Active needs).
    @ObservationIgnored private let sprites: LauncherSpriteCatalog
    @ObservationIgnored private let hooksCheck: () -> Bool

    init(store: LauncherStore = .shared, defaults: DefaultsStore = UserDefaults.desk,
         images: LauncherImages = LauncherImages(dir: LauncherImages.defaultDir),
         resolver: AppResolving = LaunchServicesResolver(), roots: [URL] = LauncherApps.roots,
         designImages: @escaping () -> Set<String> = LauncherSettingsModel.savedDesignImages,
         sprites: LauncherSpriteCatalog = .installed(),
         hooks: @escaping () -> Bool = { LauncherGuardMonitor.hooksInstalled() }) {
        self.store = store
        self.defaults = defaults
        self.images = images
        self.resolver = resolver
        self.roots = roots
        self.designImages = designImages
        self.sprites = sprites
        self.hooksCheck = hooks
    }

    /// The stored images the saved designs name (the library on disk).
    static func savedDesignImages() -> Set<String> {
        SavedDesignStore().list().reduce(into: Set<String>()) { $0.formUnion($1.design.launcherNow.images) }
    }

    var buttons: [LauncherButton] { store.model.buttons }
    var orientation: LauncherOrientation { store.model.orientation }
    var canAdd: Bool { store.model.canAdd }
    var countText: String { "\(buttons.count) of \(LauncherModel.maxButtons) buttons" }
    var imageFolder: LauncherImages { images }

    // MARK: adding

    /// Adds an installed app. Refused when Launch Services does not resolve it to an app in the three folders.
    @discardableResult
    func add(app: InstalledApp) -> Bool {
        guard hasRoom() else { return false }
        guard LauncherApps.resolve(app.bundleID, with: resolver, roots: roots) != nil else {
            status = Self.notInstalled
            return false
        }
        return append(LauncherButton(kind: .app, macTarget: app.bundleID))
    }

    /// Adds an https link with an optional label. Refused with the link rule's own reason.
    @discardableResult
    func add(link: String, label: String?) -> Bool {
        guard hasRoom() else { return false }
        let text = link.trimmingCharacters(in: .whitespacesAndNewlines)
        if let why = LauncherTarget.validateLink(text) { status = why; return false }
        return append(LauncherButton(kind: .link, target: text, label: LauncherButton.normalizeLabel(label)))
    }

    private func hasRoom() -> Bool {
        guard canAdd else { status = "A launcher holds eight buttons."; return false }
        return true
    }

    private func append(_ button: LauncherButton) -> Bool {
        let wasEmpty = buttons.isEmpty
        let next = store.model.add(button)
        guard next != store.model else { status = "That button could not be added."; return false }
        store.save(next)
        status = wasEmpty ? placeThePiece() : nil
        return true
    }

    /// The first button: the piece goes to its first free corner when it has no place yet, and the line says so.
    private func placeThePiece() -> String? {
        let layout = defaults.object(forKey: "layout") as? String ?? DeskLayout.standard
        guard let placed = store.placingFirstButton(layout: layout) else { return nil }
        defaults.set(placed.layout, forKey: "layout")
        return placed.note
    }

    // MARK: changing

    func remove(_ index: Int) {
        guard buttons.indices.contains(index) else { return }
        let gone = buttons[index].image
        store.save(store.model.remove(at: index))
        status = nil
        dropUnused(gone)
    }

    func canMove(_ index: Int, by step: Int) -> Bool {
        buttons.indices.contains(index) && buttons.indices.contains(index + step)
    }

    func move(_ index: Int, by step: Int) {
        guard canMove(index, by: step) else { return }
        store.save(store.model.move(from: index, to: index + step))
        status = nil
    }

    /// A picked PNG becomes the button's picture; a refusal says why and changes nothing.
    func setImage(_ index: Int, data: Data) {
        guard buttons.indices.contains(index) else { return }
        switch images.importPNG(data) {
        case .failure(let why): status = why.reason
        case .success(let name):
            let old = buttons[index].image
            replace(index) { $0.image = name }
            status = nil
            if old != name { dropUnused(old) }
        }
    }

    /// Back to the app's own icon (or the link glyph).
    func useAppIcon(_ index: Int) {
        guard buttons.indices.contains(index) else { return }
        let old = buttons[index].image
        replace(index) { $0.image = nil }
        dropUnused(old)
    }

    func setLabel(_ index: Int, _ text: String) {
        replace(index) { $0.label = LauncherButton.normalizeLabel(text) }
    }

    /// Saves a `#rrggbb` glow (empty clears it). Returns why a glow was refused, else nil.
    @discardableResult
    func setGlow(_ index: Int, _ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { replace(index) { $0.glow = nil }; return nil }
        guard let glow = LauncherButton.normalizeGlow(trimmed) else { return "Use a color like #ffb000." }
        replace(index) { $0.glow = glow }
        return nil
    }

    func setOrientation(_ value: LauncherOrientation) {
        var next = store.model
        next.orientation = value
        store.save(next)
    }

    /// A button that came from Windows with an app of that side only: it needs a Mac app to open anything here.
    func needsMacApp(_ index: Int) -> Bool {
        guard buttons.indices.contains(index) else { return false }
        return buttons[index].kind == .app && buttons[index].macTarget == nil
    }

    /// Points a Windows-only button at an app on this Mac; the Windows target stays for Windows.
    func chooseMacApp(at index: Int, app: InstalledApp) {
        guard buttons.indices.contains(index), buttons[index].kind == .app else { return }
        guard LauncherApps.resolve(app.bundleID, with: resolver, roots: roots) != nil else { status = Self.notInstalled; return }
        replace(index) { $0.macTarget = app.bundleID }
        status = nil
    }

    // MARK: sprites (part 2)

    /// The sprite packs installed, for the picker.
    var spriteChoices: [SpriteChoice] { sprites.list() }

    /// Gives the button a sprite (None clears it, and its behavior with it). A first sprite makes the button Alive,
    /// so picking one does something. Only an installed pack can be picked.
    func setSprite(_ index: Int, _ id: String?) {
        guard buttons.indices.contains(index) else { return }
        if let id, sprites.sprite(id) == nil { return }
        replace(index) {
            $0.sprite = id
            if id == nil {
                $0.behavior = .still
                $0.runsAway = false
            } else if $0.behavior == .still {
                $0.behavior = .alive
            }
        }
    }

    /// Still, Alive or Active. Off without a sprite; Active is refused for a pack that doesn't walk. A fourth Active
    /// is saved (it stays home, and the page says so).
    func setBehavior(_ index: Int, _ behavior: LauncherBehavior) {
        guard canChooseBehavior(index) else { return }
        if behavior == .active, !canBeActive(index) { return }
        replace(index) { $0.behavior = behavior }
    }

    func canChooseBehavior(_ index: Int) -> Bool {
        buttons.indices.contains(index) && buttons[index].sprite != nil
    }

    /// The button's pack names roam edges.
    func canBeActive(_ index: Int) -> Bool {
        guard canChooseBehavior(index), let id = buttons[index].sprite, let sprite = sprites.sprite(id) else { return false }
        return sprite.declaresEdges
    }

    /// The line under Behavior, verbatim from the spec; nil when there is nothing to say.
    func spriteNote(_ index: Int) -> String? {
        guard canChooseBehavior(index), let id = buttons[index].sprite else { return nil }
        guard let sprite = sprites.sprite(id) else { return LauncherSpritePlan.missingNote }
        if !sprite.declaresEdges { return LauncherSpritePlan.noWalkNote }
        let roles = LauncherSpritePlan.plan(store.model) { self.sprites.sprite($0) }
        return roles[index].flatMap(LauncherSpritePlan.note(for:))
    }

    // MARK: runs away (part 3)

    /// The switch needs a sprite to run on.
    func canRunAway(_ index: Int) -> Bool { canChooseBehavior(index) }

    func setRunsAway(_ index: Int, _ on: Bool) {
        guard buttons.indices.contains(index), !on || canRunAway(index) else { return }
        replace(index) { $0.runsAway = on }
    }

    /// The Catch difficulty slider shows only while Runs away is on.
    func showsCatchDifficulty(_ index: Int) -> Bool {
        buttons.indices.contains(index) && buttons[index].runsAway && buttons[index].sprite != nil
    }

    /// One step of the slider, 1 to 5.
    func setCatchLevel(_ index: Int, _ level: Int) {
        guard buttons.indices.contains(index) else { return }
        let step = CatchDifficulty.level(level).level
        guard buttons[index].catchLevel != step else { return }
        replace(index) { $0.catchLevel = step }
    }

    /// The name under the slider: Pushover to Greased.
    func catchName(_ index: Int) -> String {
        guard buttons.indices.contains(index) else { return CatchDifficulty.level(CatchDifficulty.defaultLevel).name }
        return CatchDifficulty.level(buttons[index].catchLevel).name
    }

    /// The caption under Runs away: the hooks line while they are missing, else nothing more.
    var hooksCaption: String? { LauncherGuard.hooksCaption(hooksInstalled: hooksInstalled) }

    /// Look at the hooks again (the page just appeared).
    func refreshHooks() { hooksInstalled = hooksCheck() }

    static let runsAwayCaption = "While Claude Code works, it runs. Catch it to open it."

    private func replace(_ index: Int, _ change: (inout LauncherButton) -> Void) {
        guard buttons.indices.contains(index) else { return }
        var button = buttons[index]
        change(&button)
        store.save(store.model.replace(at: index, with: button))
    }

    // MARK: pictures nothing uses

    /// Every stored image still named by something kept: the current buttons and the saved
    /// designs (`designImages`). A removal deletes only what is not in this set.
    func imagesStillUsed() -> Set<String> {
        store.model.images.union(designImages())
    }

    private func dropUnused(_ name: String?) {
        guard let name, !imagesStillUsed().contains(name) else { return }
        images.delete([name])
    }

    static let notInstalled = "That app isn't installed on this Mac."

    // MARK: rows

    /// What a row calls its button: the label, else the app's name, else the link as it is shown (the whole link,
    /// or scheme, site and an ellipsis while streamer mode is on).
    @MainActor static func rowTitle(_ b: LauncherButton, appName: String?, streamer: Bool) -> String {
        if let label = b.label, !label.isEmpty { return label }
        if b.kind == .link { return linkHost(b, streamer: streamer) }
        return b.displayName(appName: appName)
    }

    /// A link's site as a row's title says it: the host, by its codename while streamer mode is on. The whole
    /// link when it has no host.
    @MainActor static func linkHost(_ b: LauncherButton, streamer: Bool) -> String {
        let host = LauncherTarget.linkHost(b.target)
        guard !host.isEmpty else { return linkText(b, streamer: streamer) }
        return streamer ? StreamerMode.shared.mask.name(.host, host) : host // streamer: masked (the site by its codename)
    }

    /// A link as a row shows it. While streamer mode is on the path and query are hidden and the site goes by its
    /// codename (the mask's, which keeps the real name only for a shown one).
    @MainActor static func linkText(_ b: LauncherButton, streamer: Bool) -> String {
        let text = b.target ?? ""
        guard streamer else { return text }
        guard let url = URL(string: text), let scheme = url.scheme, !LauncherTarget.linkHost(text).isEmpty else { return "" }
        let host = StreamerMode.shared.mask.name(.host, LauncherTarget.linkHost(text)) // streamer: masked (the site by its codename)
        let rest = (url.path.isEmpty || url.path == "/") && url.query == nil ? "" : "/…"
        return "\(scheme)://\(host)\(rest)"
    }

    /// The line under the title: what the button opens, never the title again. A link shows the whole link; an
    /// app says "App", and names the app too when a label took the title.
    @MainActor static func rowDetail(_ b: LauncherButton, appName: String?, streamer: Bool) -> String {
        switch b.kind {
        case .link: return linkText(b, streamer: streamer)
        case .app:
            let title = rowTitle(b, appName: appName, streamer: streamer)
            guard let name = appName, !name.isEmpty, name != title else { return "App" }
            return "App, \(name)"
        }
    }
}

// MARK: - The page

/// Settings, Launcher: the buttons as a list you can add to, reorder and edit, row or column. The piece itself is
/// placed under Where each piece sits, like any other.
struct LauncherSettings: View {
    /// The button the page was opened at (the Desk's click on a button with no Mac app), nil for the top.
    var button: Int?
    @State private var model = LauncherSettingsModel()
    @State private var sheet: LauncherSheet?
    @ObservedObject private var streamer = StreamerMode.shared

    var body: some View {
        Form {
            LauncherButtonsSection(model: model, sheet: $sheet, streamer: streamer.isOn)
            LauncherListSection(model: model, sheet: $sheet, selected: button, streamer: streamer.isOn)
        }
        .formStyle(.grouped)
        .onAppear { model.refreshHooks() }
        .sheet(item: $sheet) { LauncherSheetView(model: model, sheet: $0) }
    }
}

/// Which sheet is up: the app picker (to add, or to give button `n` a Mac app) or the link form.
enum LauncherSheet: Identifiable, Equatable {
    case addApp, addLink, macApp(Int)
    var id: String {
        switch self {
        case .addApp: "add-app"
        case .addLink: "add-link"
        case .macApp(let n): "mac-app-\(n)"
        }
    }
}

private struct LauncherSheetView: View {
    let model: LauncherSettingsModel
    let sheet: LauncherSheet
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch sheet {
        case .addApp:
            LauncherAppPicker(title: "Add an app") { model.add(app: $0); dismiss() }
        case .macApp(let index):
            LauncherAppPicker(title: "Choose a Mac app") { model.chooseMacApp(at: index, app: $0); dismiss() }
        case .addLink:
            LauncherLinkSheet(model: model)
        }
    }
}

private struct LauncherButtonsSection: View {
    let model: LauncherSettingsModel
    @Binding var sheet: LauncherSheet?
    let streamer: Bool

    var body: some View {
        Section("Launcher") {
            Text("Up to eight buttons on the Desk, each opening an app on this Mac or an https link. Place the piece under Where each piece sits.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            addRow
            orientationPicker
            if let status = model.status {
                Text(status).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(status)
            }
        }
        .settingsAnchor(SettingsAnchor.deskLauncher)
    }

    private var addRow: some View {
        HStack {
            Button("Add app\u{2026}") { sheet = .addApp }
                .disabled(!model.canAdd).accessibilityLabel("Add an app to the Launcher")
            Button("Add link\u{2026}") { sheet = .addLink }
                .disabled(!model.canAdd).accessibilityLabel("Add a link to the Launcher")
            Text(model.countText).font(.caption).foregroundStyle(.secondary)
        }
    }

    private var orientationPicker: some View {
        Picker("Buttons in a", selection: Binding(get: { model.orientation }, set: { model.setOrientation($0) })) {
            Text("Row").tag(LauncherOrientation.row)
            Text("Column").tag(LauncherOrientation.column)
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("Buttons in a row or a column")
    }
}

private struct LauncherListSection: View {
    let model: LauncherSettingsModel
    @Binding var sheet: LauncherSheet?
    let selected: Int?
    let streamer: Bool

    var body: some View {
        Section("Buttons") {
            if model.buttons.isEmpty {
                Text("No buttons yet. Add an app or a link.").font(.caption).foregroundStyle(.secondary)
            }
            ForEach(Array(model.buttons.enumerated()), id: \.offset) { index, button in
                LauncherButtonRow(model: model, index: index, button: button, sheet: $sheet,
                                  selected: selected == index, streamer: streamer)
            }
        }
    }
}

/// One button: its picture, name and what it opens, then its label, glow, picture and order controls.
private struct LauncherButtonRow: View {
    let model: LauncherSettingsModel
    let index: Int
    let button: LauncherButton
    @Binding var sheet: LauncherSheet?
    let selected: Bool
    let streamer: Bool
    @State private var label = ""
    @State private var glow = ""
    @State private var glowProblem: String?

    private var title: String { LauncherSettingsModel.rowTitle(button, appName: appName, streamer: streamer) }
    private var appName: String? { LauncherRowInfo.appName(for: button) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            if model.needsMacApp(index) { macAppPrompt }
            fields
            LauncherSpriteControls(model: model, index: index, button: button)
            actions
        }
        .padding(.vertical, 2)
        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.accentColor, lineWidth: selected ? 2 : 0))
        .onAppear { label = button.label ?? ""; glow = button.glow ?? "" }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Launcher button \(index + 1): \(title)")
    }

    private var header: some View {
        HStack(spacing: 10) {
            LauncherRowPicture(button: button, images: model.imageFolder).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lineLimit(1).truncationMode(.tail)
                Text(LauncherSettingsModel.rowDetail(button, appName: appName, streamer: streamer))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.tail)
            }
            Spacer()
        }
    }

    private var macAppPrompt: some View {
        HStack {
            Text("This button has no app on this Mac.").font(.caption).foregroundStyle(.orange)
            Button("Choose a Mac app\u{2026}") { sheet = .macApp(index) }
                .accessibilityLabel("Choose a Mac app for button \(index + 1)")
        }
    }

    private var fields: some View {
        HStack {
            TextField("Label", text: $label, prompt: Text("Shown under the button"))
                .textFieldStyle(.roundedBorder)
                .onSubmit { model.setLabel(index, label) }
                .onChange(of: label) { _, new in model.setLabel(index, String(new.prefix(LauncherButton.maxLabel))) }
                .accessibilityLabel("Label for button \(index + 1), 24 characters at most")
            TextField("Glow", text: $glow, prompt: Text("#ffb000"))
                .textFieldStyle(.roundedBorder)
                .frame(width: 150)
                .onSubmit { glowProblem = model.setGlow(index, glow) }
                .accessibilityLabel("Glow color for button \(index + 1)")
        }
        .overlay(alignment: .bottomLeading) {
            if let glowProblem { Text(glowProblem).font(.caption2).foregroundStyle(.orange).offset(y: 14) }
        }
    }

    private var actions: some View {
        HStack {
            Button("Change image\u{2026}") { LauncherImagePick.choose { model.setImage(index, data: $0) } }
                .accessibilityLabel("Change image for button \(index + 1)")
            if button.image != nil {
                Button(button.kind == .app ? "Use the app's icon" : "Use the link icon") { model.useAppIcon(index) }
                    .accessibilityLabel("Use the default picture for button \(index + 1)")
            }
            Spacer()
            Button { model.move(index, by: -1) } label: { Image(systemName: "arrow.up") }
                .disabled(!model.canMove(index, by: -1)).accessibilityLabel("Move button \(index + 1) up")
            Button { model.move(index, by: 1) } label: { Image(systemName: "arrow.down") }
                .disabled(!model.canMove(index, by: 1)).accessibilityLabel("Move button \(index + 1) down")
            Button(role: .destructive) { model.remove(index) } label: { Image(systemName: "trash") }
                .accessibilityLabel("Remove button \(index + 1)")
        }
        .buttonStyle(.borderless)
    }
}

/// A button's picture in a row: its stored image, else its app's icon, else the link glyph, else the first letter.
private struct LauncherRowPicture: View {
    let button: LauncherButton
    let images: LauncherImages

    var body: some View {
        if let image = picture {
            Image(nsImage: image).resizable().scaledToFit()
        } else if button.kind == .link {
            // The Desk's own link picture (LauncherArt.linkGlyph), so a row looks like the button it lists.
            Image(systemName: "link.circle").resizable().scaledToFit().foregroundStyle(.secondary)
        } else {
            RoundedRectangle(cornerRadius: 6).stroke(.secondary.opacity(0.5))
                .overlay(Text(initial).foregroundStyle(.secondary))
        }
    }

    private var picture: NSImage? {
        if let name = button.image, let url = images.url(for: name), let image = NSImage(contentsOf: url) { return image }
        if let url = LauncherRowInfo.appURL(for: button) { return LauncherApps.icon(for: url, pixels: 68) }
        return nil
    }

    private var initial: String { String(button.displayName(appName: nil).prefix(1)).uppercased() }
}

/// What a row asks Launch Services about its button.
enum LauncherRowInfo {
    static func appURL(for button: LauncherButton, resolver: AppResolving = LaunchServicesResolver()) -> URL? {
        guard button.kind == .app, let id = button.macTarget else { return nil }
        return LauncherApps.resolve(id, with: resolver)
    }

    static func appName(for button: LauncherButton) -> String? {
        guard let url = appURL(for: button) else { return nil }
        let info = Bundle(url: url)?.infoDictionary ?? [:]
        return (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? url.deletingPathExtension().lastPathComponent
    }
}

/// The open panel for a button's picture: one PNG. The model checks the bytes.
enum LauncherImagePick {
    static func choose(_ picked: @escaping (Data) -> Void) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = "Choose a PNG for this button."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        picked((try? Data(contentsOf: url)) ?? Data())
    }
}
