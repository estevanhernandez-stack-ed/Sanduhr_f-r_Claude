import Foundation
import Observation

/// The Launcher's buttons as the Desk draws them (spec §4, §5): `deskLauncher` in the Desk suite, the same JSON object
/// Windows keeps as `desk_launcher`, written as one JSON string so `defaults read` shows it. A value that is not
/// there, or not a launcher, reads as no buttons. Settings, Launcher writes it through `save`; the piece and the
/// click areas read `model`.
@Observable
final class LauncherStore {
    static let shared = LauncherStore()

    private(set) var model: LauncherModel
    /// The button a click just pressed, for its short dip; DeskController sets it and clears it a moment later.
    var pressed: Int?
    @ObservationIgnored private let defaults: DefaultsStore

    init(defaults: DefaultsStore = UserDefaults.desk) {
        self.defaults = defaults
        model = Self.read(defaults)
    }

    /// Stores `new` as it stands (the caller has already kept it inside the format) and tells the Desk's click areas.
    func save(_ new: LauncherModel) {
        guard new != model else { return }
        model = new
        if let text = Self.text(new) { defaults.set(text, forKey: LauncherModel.key) }
    }

    /// The model as the one JSON string the Desk suite keeps (also what a design Apply writes).
    static func text(_ model: LauncherModel) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: model.json(), options: [.sortedKeys]) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// Reads the saved value again (the Desk suite changed under us: a design applied, Reset).
    func reload() {
        let fresh = Self.read(defaults)
        if fresh != model { model = fresh }
    }

    static func read(_ defaults: DefaultsStore) -> LauncherModel {
        switch defaults.object(forKey: LauncherModel.key) {
        case let text as String:
            guard let data = text.data(using: .utf8), let object = try? JSONSerialization.jsonObject(with: data) else { return .empty }
            return LauncherModel.parse(object)
        case let data as Data:
            return LauncherModel.parse(try? JSONSerialization.jsonObject(with: data))
        case let object as [String: Any]:
            return LauncherModel.parse(object)
        default:
            return .empty
        }
    }

    /// The smoke tools' made-up buttons (`smoke do launcher-test …`), saved as Settings saves them.
    func debug(_ test: DebugAction.LauncherTest) {
        var next = model
        switch test {
        case .addApp where next.canAdd: next.buttons.append(LauncherButton(kind: .app, macTarget: "com.apple.TextEdit"))
        case .addLink where next.canAdd: next.buttons.append(LauncherButton(kind: .link, target: "https://example.com/"))
        case .clear: next.buttons = []
        default: return
        }
        save(next)
    }

    // MARK: First placement

    /// The corners the first button looks at, in order (Windows' rule).
    static let cornerOrder: [DeskAnchor] = [.bl, .br, .tl, .tr]

    /// Where the piece goes when its first button is added while it is unplaced: the first free corner among bottom
    /// left, bottom right, top left, top right (else bottom left), and the sentence Settings says.
    func firstPlacement(in arrangement: DeskArrangement) -> (DeskAnchor, String) {
        let anchor = Self.cornerOrder.first { corner in !arrangement.pieces.contains { $0.anchor == corner } } ?? .bl
        return (anchor, "Placed at \(anchor.name.lowercased()). Move it under Where each piece sits.")
    }

    /// The layout with the piece placed at its first corner, and the sentence; nil when it is already placed.
    func placingFirstButton(layout: String) -> (layout: String, note: String)? {
        var arrangement = DeskArrangement(layout)
        guard arrangement.placement(LauncherModel.widget) == nil else { return nil }
        let (anchor, note) = firstPlacement(in: arrangement)
        arrangement.place(LauncherModel.widget, at: anchor)
        return (arrangement.string, note)
    }
}
