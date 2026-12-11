import Foundation

/// Settings, Weather: how the places a Look up found read while streamer mode is on, and the line saying why the
/// Desk shows no weather. Ported from Windows' `WeatherPicker.cs`. A hidden place reads as its region and country
/// ("Texas, United States"), never its name, so the right one can still be picked on stream; repeats are numbered
/// in list order. Pure: the caller says which places streamer mode hides and how a codename reads. A city's book
/// key is its full label, the one the Desk's weather piece uses too.
enum WeatherPicker {
    static let needsCityAndDesk = "No weather on the Desk yet: pick a city below, and turn the Desk on in Settings, Desk."
    static let needsCity = "Pick a city below to see the weather on the Desk."
    static let needsDesk = "The Desk is off, so the weather isn't showing. Turn it on in Settings, Desk."
    static let placesHiddenNote = "Streamer mode hides city names and shows each place's region and country. Turn it off to see the names."

    /// "Texas, United States", skipping empty parts; nil when the place has neither.
    static func region(_ place: WeatherPlace) -> String? {
        let parts = [place.admin, place.country].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    /// One row per place, in order. A place `hides` marks reads as its region, or its codename when it has none;
    /// any other place reads as its full label. A row text seen before gets " (2)", " (3)" and so on.
    static func rows(_ places: [WeatherPlace], hides: (WeatherPlace) -> Bool, codename: (WeatherPlace) -> String) -> [String] {
        var seen: [String: Int] = [:]
        return places.map { place in
            let text = hides(place) ? (region(place) ?? codename(place)) : place.label // streamer: masked — a place the mask hides reads as its region or codename
            let n = (seen[text] ?? 0) + 1
            seen[text] = n
            return n == 1 ? text : "\(text) (\(n))"
        }
    }

    /// The rows for a Look up's results under `mask`. Off, every place reads as its label. Assigns nothing for a
    /// place with a region; a place with neither takes its codename, as it does on the Desk.
    static func labels(for results: [WeatherPlace], mask: StreamerMask) -> [String] {
        rows(results,
             hides: { mask.hides(.city, $0.label) },
             codename: { mask.name(.city, $0.label) }) // streamer: masked — a place with no region or country reads as its codename
    }

    /// Why the Desk shows no weather: no city picked, the Desk off, or both. Nil when neither holds.
    static func whyNoWeather(hasPlace: Bool, deskOn: Bool) -> String? {
        switch (hasPlace, deskOn) {
        case (false, false): needsCityAndDesk
        case (false, true): needsCity
        case (true, false): needsDesk
        default: nil
        }
    }
}

extension DeskWeatherShown {
    /// The weather piece's state as the Desk draws it: while on, the heading is the nickname the person typed, else
    /// the city's codename. The piece reads `nickname` as "the name to show", so this is the whole change.
    func masked(_ mask: StreamerMask) -> DeskWeatherShown {
        guard mask.on, let place else { return self }
        var copy = self
        copy.nickname = mask.weatherName(place: place.label, nickname: nickname) // streamer: masked — the weather piece's heading
        return copy
    }
}

extension WeatherPageModel {
    /// "Fort Worth, Texas, United States", or "No city set"; while on, the nickname, else the city's codename.
    func placeText(mask: StreamerMask) -> String {
        guard mask.on, let place = saved.place else { return placeText }
        return mask.weatherName(place: place.label, nickname: saved.nickname) // streamer: masked — the saved city on the Weather page
    }
}
