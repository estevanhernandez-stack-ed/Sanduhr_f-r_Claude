import Testing
@testable import Sanduhr

/// The widget's pin button shows and speaks its state (Windows' Keep on top look, ca010d49).
@Suite struct PinButtonLookTests {
    @Test func offAndOnReadDifferently() {
        let off = PinButtonLook(pinned: false, subtle: false)
        let on = PinButtonLook(pinned: true, subtle: false)
        #expect(off.symbol == "pin.slash" && on.symbol == "pin.fill")
        #expect(off.value == "Off" && on.value == "On")
        #expect(off.label == "Keep the widget on top" && on.label == off.label)
        #expect(off.help == "Keep the widget on top (off, click to turn on)")
        #expect(on.help == "Keep the widget on top (on, click to turn off)")
    }

    @Test func subtleModePinsToTheDesktop() {
        let on = PinButtonLook(pinned: true, subtle: true)
        #expect(on.label == "Pin to desktop")
        #expect(on.help == "Pin to desktop (on, click to turn off)")
    }
}
