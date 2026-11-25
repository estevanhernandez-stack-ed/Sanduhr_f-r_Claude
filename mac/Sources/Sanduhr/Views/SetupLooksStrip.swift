import SwiftUI

/// "Start with a look" in the setup window (2.49, spec 6): the five ready-made looks as small cards in one sideways row,
/// since the window is a fixed 480 points wide. A card marks it as picked (the checkmark a compact card shows for
/// `isCurrent`); a second click clears it. Nothing is applied here: Continue does it, after the desktop choice.
struct SetupLooksStrip: View {
    @Bindable var model: SetupViewModel
    @State private var fits: [String: DeskLookFit.Result] = [:]
    @State private var crop: CGImage?
    @State private var screen = DeskLookScreen.current()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(SetupCopy.startWithLook)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal, showsIndicators: true) {
                HStack(spacing: 8) { cards }
                    .padding(.vertical, 2)
            }
            .disabled(!model.lookEnabled)
            .opacity(model.lookEnabled ? 1 : 0.5)
        }
        .onAppear { load() }
    }

    @ViewBuilder
    private var cards: some View {
        ForEach(Self.cards(picked: model.look, fit: { fits[$0.id] }), id: \.id) { card in
            if let look = DeskReadyLooks.look(card.id), let fit = fits[card.id] {
                DeskLookCard(look: look, model: card, fit: fit, crop: crop, screen: screen, compact: true) {
                    model.pickLook(card.id)
                }
            }
        }
    }

    private func load() {
        let applier = DeskLookApplier.shared
        var fitted: [String: DeskLookFit.Result] = [:]
        for look in DeskReadyLooks.all { fitted[look.id] = applier.fit(look) }
        fits = fitted
        crop = DeskLookCrop.mainDisplay()
        screen = DeskLookScreen.current()
    }

    /// The five cards for the strip. A card is "current" here when it is the pick, not when it is the Desk, so the
    /// strip's mark and the spoken "Picked." follow the choice.
    static func cards(picked: String?, fit: (DeskReadyLook) -> DeskLookFit.Result?) -> [DeskLookCardModel] {
        DeskReadyLooks.all.map { look in
            let note = fit(look)?.notes.first
            let isPicked = look.id == picked
            var label = "\(look.name) look. \(look.blurb)"
            if let note { label += " \(note)" }
            if isPicked { label += " \(SetupCopy.lookPicked)" }
            return DeskLookCardModel(id: look.id, name: look.name, blurb: look.blurb, accessibilityLabel: label,
                                     note: note, isCurrent: isPicked)
        }
    }
}
