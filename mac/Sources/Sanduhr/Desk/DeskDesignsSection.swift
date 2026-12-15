import SwiftUI

/// Settings, Desk, Designs (Windows' `DesignsSettingsPanel`): the saved designs, newest first, each with Switch to,
/// Rename, Pin or Unpin and Delete. The store (SavedDesigns.swift) does the work and answers with the status line.
/// Like Windows, Delete asks nothing: the row goes and the line says so.

/// The section's copy, exact.
enum DeskDesignsCopy {
    static let title = "Designs"
    static let intro = "Every design Claude applies is kept here, with the Desk it replaced, and any Desk you save yourself. Ten are kept; the oldest goes first, and a pinned design is never dropped."
    static let empty = "No designs yet. Save this Desk, or the first one is kept when Claude changes your Desk."
    static let renameTitle = "Rename design"
    static let renameField = "New name"
    static let saveButton = "Save this Desk"
    static let saveTitle = "Save this Desk"
    static let saveField = "Name"

    /// Save is enabled once the name has something in it after the store's own cleaning.
    static func canSave(_ name: String) -> Bool { DeskDesignLibrary.normalizeName(name) != nil }

    static func countLine(_ n: Int) -> String {
        switch n {
        case 0: return ""
        case 1: return "1 design kept."
        default: return "\(n) designs kept."
        }
    }
}

/// One row of the list.
struct DeskDesignRow: Equatable, Identifiable {
    let id: String
    let name: String
    let pinned: Bool
    let appliedAt: Date

    init(_ d: SavedDesign) { id = d.id; name = d.name; pinned = d.pinned; appliedAt = d.appliedAt }

    var pinTitle: String { pinned ? "Unpin" : "Pin" }
    var switchLabel: String { "Switch to \(name)" }
    var renameLabel: String { "Rename \(name)" }
    var pinLabel: String { "\(pinTitle) \(name)" }
    var deleteLabel: String { "Delete \(name)" }
    /// What a screen reader says for the row.
    var summary: String { "\(name)\(pinned ? ", pinned" : ""), \(appliedText())" }

    func appliedText(timeZone: TimeZone = .current, locale: Locale = .current) -> String {
        var style = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale, timeZone: timeZone)
        style.locale = locale
        return "Applied " + appliedAt.formatted(style)
    }
}

/// The list and the status line. The store is not observable, so every action reads the list again.
@MainActor
@Observable
final class DeskDesignsModel {
    @ObservationIgnored private let store: SavedDesignStore
    private(set) var rows: [DeskDesignRow] = []
    var status = ""

    init(store: SavedDesignStore) {
        self.store = store
        reload()
    }

    var isEmpty: Bool { rows.isEmpty }
    var countLine: String { DeskDesignsCopy.countLine(rows.count) }

    func reload() { rows = store.list().map(DeskDesignRow.init) }

    private func done(_ r: SavedDesignResult) { status = r.message; reload() }

    func switchTo(_ id: String) { done(store.switchTo(id)) }

    func togglePin(_ id: String) {
        guard let row = rows.first(where: { $0.id == id }) else { return done(store.setPinned(id, true)) }
        done(store.setPinned(id, !row.pinned))
    }

    func delete(_ id: String) { done(store.delete(id)) }

    /// Save this Desk: the Desk as it is, under `name`; the store answers with the status line.
    func saveCurrent(name: String) { done(store.save(name: name)) }

    /// An unchanged name does nothing (Windows); an empty one is the store's "A design needs a name."
    func rename(_ id: String, to name: String) {
        if let clean = DeskDesignLibrary.normalizeName(name), rows.first(where: { $0.id == id })?.name == clean { return }
        done(store.rename(id, name))
    }
}

/// Settings, Desk, Designs.
struct DeskDesignsSection: View {
    @State private var model = DeskDesignsModel(store: DeskDesignProposalHandoff.shared.designs)
    @State private var renaming: DeskDesignRow?
    @State private var newName = ""
    @State private var saving = false
    @State private var saveName = ""

    var body: some View {
        Section(DeskDesignsCopy.title) {
            header
            Button(DeskDesignsCopy.saveButton) { saveName = ""; saving = true }
                .accessibilityLabel(DeskDesignsCopy.saveButton)
            if !model.status.isEmpty {
                Text(model.status).font(.caption).foregroundStyle(.secondary)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            if model.isEmpty {
                Text(DeskDesignsCopy.empty).font(.caption).foregroundStyle(.secondary)
            }
            ForEach(model.rows) { row in
                DeskDesignRowView(row: row, model: model) { newName = row.name; renaming = row }
            }
        }
        .onAppear { model.reload() }
        .sheet(isPresented: $saving) {
            DeskDesignSaveSheet(name: $saveName) { model.saveCurrent(name: saveName) }
        }
        .sheet(item: $renaming) { row in
            DeskDesignRenameSheet(name: $newName) { model.rename(row.id, to: newName) }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            if !model.countLine.isEmpty { Text(model.countLine).font(.caption).foregroundStyle(.secondary) }
            Text(DeskDesignsCopy.intro).font(.caption).foregroundStyle(.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .settingsAnchor(SettingsAnchor.deskDesigns)
    }
}

private struct DeskDesignRowView: View {
    let row: DeskDesignRow
    let model: DeskDesignsModel
    let rename: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(row.name).lineLimit(1).truncationMode(.tail)
                Text(row.appliedText()).font(.caption).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(row.summary)
            Spacer()
            Button("Switch to") { model.switchTo(row.id) }.accessibilityLabel(row.switchLabel)
            Button("Rename", action: rename).accessibilityLabel(row.renameLabel)
            Button(row.pinTitle) { model.togglePin(row.id) }.accessibilityLabel(row.pinLabel)
            Button("Delete") { model.delete(row.id) }.accessibilityLabel(row.deleteLabel)
        }
    }
}

private struct DeskDesignRenameSheet: View {
    @Binding var name: String
    let commit: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(DeskDesignsCopy.renameTitle).font(.headline)
            TextField(DeskDesignsCopy.renameField, text: $name)
                .onSubmit { commit(); dismiss() }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Rename") { commit(); dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 320)
    }
}

private struct DeskDesignSaveSheet: View {
    @Binding var name: String
    let commit: () -> Void
    @Environment(\.dismiss) private var dismiss

    private var canSave: Bool { DeskDesignsCopy.canSave(name) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(DeskDesignsCopy.saveTitle).font(.headline)
            TextField(DeskDesignsCopy.saveField, text: $name)
                .onSubmit(save)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction).disabled(!canSave)
            }
        }
        .padding(20)
        .frame(width: 320)
    }

    private func save() {
        guard canSave else { return }
        commit()
        dismiss()
    }
}
