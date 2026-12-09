using Sanduhr.Core;
using Xunit;

namespace Sanduhr.Tests;

/// <summary>Weather's place list under streamer mode (region and country, not codenames) and the line saying why no weather shows.</summary>
public class WeatherPickerTests
{
    private static WeatherPlace P(string name, string? admin, string? country) => WeatherPlace.Create(name, admin, country, 1, 2);

    private static readonly Func<WeatherPlace, bool> HidesAll = _ => true;
    private static string Code(WeatherPlace p) => "Code-" + p.Name.Length;

    [Fact]
    public void A_hidden_place_shows_its_region_and_country_and_never_its_name()
    {
        var rows = WeatherPicker.Rows([P("Qxcity", "Texas", "United States")], HidesAll, Code);
        Assert.Equal(["Texas, United States"], rows);
    }

    [Fact]
    public void A_place_with_only_a_country_shows_the_country()
    {
        Assert.Equal(["Germany"], WeatherPicker.Rows([P("Qxtown", null, "Germany")], HidesAll, Code));
        Assert.Equal(["Bavaria"], WeatherPicker.Rows([P("Qxtown", " Bavaria ", "")], HidesAll, Code));
    }

    [Fact]
    public void A_place_with_no_region_or_country_falls_back_to_its_codename()
    {
        var rows = WeatherPicker.Rows([P("Qxville", null, " ")], HidesAll, Code);
        Assert.Equal(["Code-7"], rows);
    }

    [Fact]
    public void Repeated_rows_are_numbered_in_list_order()
    {
        var rows = WeatherPicker.Rows(
            [P("Qxa", "Texas", "United States"), P("Qxb", "Ohio", "United States"), P("Qxc", "Texas", "United States"), P("Qxd", "Texas", "United States")],
            HidesAll, Code);
        Assert.Equal(["Texas, United States", "Ohio, United States", "Texas, United States (2)", "Texas, United States (3)"], rows);
    }

    [Fact]
    public void A_place_streamer_mode_does_not_hide_keeps_its_full_name()
    {
        var shown = P("Fort Worth", "Texas", "United States");
        var rows = WeatherPicker.Rows([shown, P("Qxcity", "Texas", "United States")], p => p != shown, Code);
        Assert.Equal(["Fort Worth, Texas, United States", "Texas, United States"], rows);
    }

    [Fact]
    public void No_places_give_no_rows() => Assert.Empty(WeatherPicker.Rows([], HidesAll, Code));

    [Theory]
    [InlineData(false, false, SettingsNames.WeatherNeedsCityAndDesk)]
    [InlineData(false, true, SettingsNames.WeatherNeedsCity)]
    [InlineData(true, false, SettingsNames.WeatherNeedsDesk)]
    [InlineData(true, true, null)]
    public void The_line_says_what_keeps_the_weather_off_the_Desk(bool hasPlace, bool deskOn, string? expected) =>
        Assert.Equal(expected, WeatherPicker.WhyNoWeather(hasPlace, deskOn));

    [Fact]
    public void The_new_sentences_pass_the_copy_rules()
    {
        foreach (var s in new[] { SettingsNames.WeatherNeedsCityAndDesk, SettingsNames.WeatherNeedsCity, SettingsNames.WeatherNeedsDesk, SettingsNames.PlacesHiddenNote })
        {
            Assert.Empty(SettingsNames.PathProblems(s));
            Assert.Empty(SettingsNames.RetiredNames(s));
            Assert.DoesNotContain("—", s);
            Assert.EndsWith(".", s);
        }
        Assert.Contains("region and country", SettingsNames.PlacesHiddenNote);
    }
}
