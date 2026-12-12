import Foundation
import SwiftUI

/// How an account label reads on screen while streamer mode may be on. The label stays the key
/// everywhere else (switching, the registry, exports); only what is drawn goes through here.
enum AccountDisplay {
    /// What the chip and the Desk line append for a minute after an automatic switch.
    static let inUseSuffix = " (in use)"

    /// The label, or its codename while on and not shown.
    static func label(_ label: String, mask: StreamerMask) -> String {
        mask.name(.account, label) // streamer: masked — account label on screen
    }

    /// A Mods note that spells a seat's label out ("Turned on in Work but not installed", "Work:
    /// some files couldn't be read") with the label read as its codename. Only the places the
    /// notes put a label are rewritten, so a label that is a common word costs nothing elsewhere.
    /// The longest label goes first, so one that contains another is not cut short.
    static func relabel(_ text: String, labels: [String], mask: StreamerMask) -> String {
        guard mask.on else { return text }
        var out = text
        for real in labels.sorted(by: { $0.count > $1.count }) where !real.isEmpty {
            let code = label(real, mask: mask)
            if out.hasPrefix(real + ": ") { out = code + out.dropFirst(real.count) }
            for end in [".", ":", " but "] {
                out = out.replacingOccurrences(of: " in \(real)\(end)", with: " in \(code)\(end)")
            }
        }
        return out
    }

    /// The chip's or the Desk line's text: a label, or "Work (in use)". The suffix is ours, not a name.
    static func chip(_ text: String, mask: StreamerMask) -> String {
        guard mask.on else { return text }
        if text.hasSuffix(inUseSuffix) {
            let base = String(text.dropLast(inUseSuffix.count))
            return label(base, mask: mask) + inUseSuffix
        }
        return label(text, mask: mask)
    }
}

extension DeskUsage {
    /// The same numbers with the account named by its codename (nil stays nil: one account has no label).
    func masked(_ mask: StreamerMask) -> DeskUsage {
        guard mask.on, let account else { return self }
        var out = self
        out.account = AccountDisplay.chip(account, mask: mask) // streamer: masked — the Desk's Claude line names the account
        return out
    }
}

/// An account's label as a line of text that flips with streamer mode without reopening anything.
struct AccountName: View {
    let label: String
    @ObservedObject private var streamer = StreamerMode.shared

    init(_ label: String) { self.label = label }

    var body: some View {
        Text(AccountDisplay.label(label, mask: streamer.mask)) // streamer: masked — account label on screen
    }
}

extension Seat {
    /// The seat's label as it is drawn: its account codename while streamer mode is on.
    func shownLabel(_ mask: StreamerMask) -> String {
        AccountDisplay.label(label, mask: mask) // streamer: masked — a seat label is an account label
    }
}

extension CatalogChip {
    /// The chip's seat label as it is drawn.
    func shownLabel(_ mask: StreamerMask) -> String {
        AccountDisplay.label(label, mask: mask) // streamer: masked — a seat label is an account label
    }
}
