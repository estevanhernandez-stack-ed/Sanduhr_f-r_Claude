import SwiftUI

/// The line beside an export button while streamer mode is on: the file still holds the real names.
struct ExportKeepsNames: View {
    @ObservedObject private var streamer = StreamerMode.shared

    var body: some View {
        if let note = StreamerUsage.exportNote(mask: streamer.mask) {
            Text(note).font(.caption).foregroundStyle(.secondary) // streamer: export — the CSV keeps real names, and says so
        }
    }
}
