namespace Sanduhr.Core;

/// <summary>
/// Settings, Weather: how the places a Look up found read while streamer mode is on, and the line saying why the Desk shows no
/// weather. A hidden place reads as its region and country ("Texas, United States"), never its name, so the right one can still be
/// picked on stream; repeats are numbered in list order. Pure: the caller says which places streamer mode hides and how a codename reads.
/// </summary>
public static class WeatherPicker
{
    /// <summary>"Texas, United States", skipping empty parts; null when the place has neither.</summary>
    public static string? Region(WeatherPlace place)
    {
        var parts = new[] { place.Admin, place.Country }.Where(p => !string.IsNullOrWhiteSpace(p)).Select(p => p!.Trim()).ToArray();
        return parts.Length == 0 ? null : string.Join(", ", parts);
    }

    /// <summary>
    /// One row per place, in order. A place <paramref name="hides"/> marks reads as its <see cref="Region"/>, or its codename when it has
    /// none; any other place reads as its full label. A row text seen before gets " (2)", " (3)" and so on.
    /// </summary>
    public static IReadOnlyList<string> Rows(IReadOnlyList<WeatherPlace> places, Func<WeatherPlace, bool> hides, Func<WeatherPlace, string> codename)
    {
        var seen = new Dictionary<string, int>(StringComparer.Ordinal);
        var rows = new List<string>(places.Count);
        foreach (var place in places)
        {
            string text = hides(place) ? Region(place) ?? codename(place) : place.Label;
            int n = seen[text] = seen.GetValueOrDefault(text) + 1;
            rows.Add(n == 1 ? text : $"{text} ({n})");
        }
        return rows;
    }

    /// <summary>Why the Desk shows no weather: no city picked, the Desk off, or both. Null when neither holds.</summary>
    public static string? WhyNoWeather(bool hasPlace, bool deskOn) => (hasPlace, deskOn) switch
    {
        (false, false) => SettingsNames.WeatherNeedsCityAndDesk,
        (false, true) => SettingsNames.WeatherNeedsCity,
        (true, false) => SettingsNames.WeatherNeedsDesk,
        _ => null,
    };
}
