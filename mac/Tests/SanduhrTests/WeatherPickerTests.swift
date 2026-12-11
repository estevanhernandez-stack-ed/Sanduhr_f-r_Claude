import Foundation
import Testing
@testable import Sanduhr

/// Settings, Weather on stream: the places a Look up found read as region and country, numbered when two read the
/// same, and searching writes nothing to the book. Every name is made up.
@Suite("WeatherPicker")
struct WeatherPickerTests {
    func place(_ name: String, _ admin: String?, _ country: String?) -> WeatherPlace {
        .create(name, admin: admin, country: country, lat: 1, lon: 2)
    }

    func book() -> CodenameBook { CodenameBook(salt: Data(0..<32), withDefaults: false) }

    func mask(_ book: CodenameBook) -> StreamerMask {
        StreamerMask(on: true, book: book, home: "/Users/demo", userName: "demo")
    }

    @Test func regionSkipsEmptyParts() {
        #expect(WeatherPicker.region(place("Qxville", "Illinois", "United States")) == "Illinois, United States")
        #expect(WeatherPicker.region(place("Qxville", nil, "United States")) == "United States")
        #expect(WeatherPicker.region(place("Qxville", " ", nil)) == nil)
    }

    @Test func onReadsRegionAndCountryAndNumbersRepeats() {
        let places = [place("Qxville", "Illinois", "United States"), place("Qxville", "Illinois", "United States"),
                      place("Qxville", "Missouri", "United States"), place("Qxville", "Illinois", "United States")]
        let labels = WeatherPicker.labels(for: places, mask: mask(book()))
        #expect(labels == ["Illinois, United States", "Illinois, United States (2)", "Missouri, United States",
                           "Illinois, United States (3)"])
        #expect(!labels.joined().contains("Qxville"))
    }

    @Test func searchingWritesNothingToTheBook() {
        let b = book()
        let m = mask(b)
        _ = WeatherPicker.labels(for: [place("Qxville", "Illinois", "United States")], mask: m)
        #expect(b.count == 0)
    }

    @Test func aPlaceWithNeitherKeepsItsCodename() {
        let m = mask(book())
        let p = place("Qxville", nil, nil)
        let labels = WeatherPicker.labels(for: [p], mask: m)
        #expect(labels == [m.name(.city, p.label)])
        #expect(labels[0] != "Qxville")
    }

    @Test func anAllowlistedCityKeepsItsName() {
        let b = book()
        b.setShown(.city, "Qxville, Illinois, United States", true)
        let labels = WeatherPicker.labels(for: [place("Qxville", "Illinois", "United States")], mask: mask(b))
        #expect(labels == ["Qxville, Illinois, United States"])
    }

    @Test func offReadsTheFullLabelAndNumbersNothing() {
        let places = [place("Qxville", "Illinois", "United States"), place("Qxville", "Missouri", "United States")]
        #expect(WeatherPicker.labels(for: places, mask: .off) == places.map(\.label))
    }

    @Test func whyNoWeatherFollowsTheTwoSwitches() {
        #expect(WeatherPicker.whyNoWeather(hasPlace: false, deskOn: false) == WeatherPicker.needsCityAndDesk)
        #expect(WeatherPicker.whyNoWeather(hasPlace: false, deskOn: true) == WeatherPicker.needsCity)
        #expect(WeatherPicker.whyNoWeather(hasPlace: true, deskOn: false) == WeatherPicker.needsDesk)
        #expect(WeatherPicker.whyNoWeather(hasPlace: true, deskOn: true) == nil)
    }
}
