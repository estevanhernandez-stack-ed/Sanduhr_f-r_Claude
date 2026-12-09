using System.Text;
using System.Text.Json;
using Sanduhr.App.Updates;
using Velopack.Logging;
using Velopack.Sources;

namespace Sanduhr.App.Tests;

/// <summary>
/// Velopack's GithubSource reads only the 10 newest releases, and the Mac app releases on the same repo with no assets.
/// Ten Mac releases after a Windows one would hide every Windows feed and GitHub installs would stop updating, silently.
/// WindowsGithubSource reads 100 in one request and keeps the newest 10 that carry a Windows feed.
/// </summary>
public sealed class WindowsGithubSourceTests
{
    private const string Repo = "https://github.com/example/app";
    private static readonly DateTime T0 = new(2026, 1, 1, 0, 0, 0, DateTimeKind.Utc);

    private static GithubRelease Windows(string v, int day, bool pre = false) => new()
    {
        Name = "v" + v,
        Prerelease = pre,
        PublishedAt = T0.AddDays(day),
        Assets =
        [
            new GithubReleaseAsset { Name = $"626Labs.Sanduhr-{v}-full.nupkg", BrowserDownloadUrl = $"{Repo}/releases/download/v{v}/626Labs.Sanduhr-{v}-full.nupkg" },
            new GithubReleaseAsset { Name = "releases.win.json", BrowserDownloadUrl = $"{Repo}/releases/download/v{v}/releases.win.json" },
        ],
    };

    private static GithubRelease Mac(string v, int day) => new() { Name = "Mac " + v, PublishedAt = T0.AddDays(day) };

    [Fact]
    public void The_window_skips_releases_without_a_Windows_feed()
    {
        var all = new List<GithubRelease> { Windows("1.0.0", 0) };
        for (int i = 1; i <= 12; i++) all.Add(Mac($"2.{i}.0", i));

        var window = WindowsGithubSource.Window([.. all], includePrereleases: false);

        Assert.Equal(["v1.0.0"], window.Select(r => r.Name));
    }

    [Fact]
    public void The_window_keeps_the_newest_ten_newest_first()
    {
        var all = Enumerable.Range(0, 14).Select(i => Windows($"1.{i}.0", i)).Reverse().ToArray();

        var window = WindowsGithubSource.Window(all, includePrereleases: false);

        Assert.Equal(WindowsGithubSource.WindowSize, window.Length);
        Assert.Equal("v1.13.0", window[0].Name);
        Assert.Equal("v1.4.0", window[^1].Name);
    }

    [Fact]
    public void The_window_drops_prereleases_unless_asked()
    {
        var all = new[] { Windows("1.1.0-beta", 2, pre: true), Windows("1.0.0", 1) };

        Assert.Equal(["v1.0.0"], WindowsGithubSource.Window(all, includePrereleases: false).Select(r => r.Name));
        Assert.Equal(["v1.1.0-beta", "v1.0.0"], WindowsGithubSource.Window(all, includePrereleases: true).Select(r => r.Name));
    }

    [Fact]
    public void The_arm64_feed_counts_as_a_Windows_feed()
    {
        var arm = new GithubRelease
        {
            Name = "v1.0.0",
            PublishedAt = T0,
            Assets = [new GithubReleaseAsset { Name = "releases.win-arm64.json", BrowserDownloadUrl = "x" }],
        };

        Assert.Single(WindowsGithubSource.Window([arm], includePrereleases: false));
    }

    [Fact]
    public async Task A_Windows_release_behind_twelve_Mac_releases_still_feeds_the_update()
    {
        var all = new List<GithubRelease>();
        for (int i = 12; i >= 1; i--) all.Add(Mac($"2.{i}.0", 100 + i));
        all.Add(Windows("5.0.0", 50));
        var downloader = new FakeDownloader(JsonSerializer.Serialize(all));
        var source = new WindowsGithubSource(Repo, downloader);

        var feed = await source.GetReleaseFeed(NullVelopackLogger.Instance, null, "win");

        var list = Assert.Single(downloader.Strings);
        Assert.Equal("https://api.github.com/repos/example/app/releases?per_page=100&page=1", list);
        Assert.Equal(["5.0.0"], feed.Assets.Select(a => a.Version!.ToString()));
        Assert.Equal([$"{Repo}/releases/download/v5.0.0/releases.win.json"], downloader.Bytes);
    }

    private sealed class FakeDownloader(string releasesJson) : IFileDownloader
    {
        public List<string> Strings { get; } = [];
        public List<string> Bytes { get; } = [];

        public Task<string> DownloadString(string url, IDictionary<string, string>? headers = null, double timeout = 30)
        {
            Strings.Add(url);
            return Task.FromResult(releasesJson);
        }

        public Task<byte[]> DownloadBytes(string url, IDictionary<string, string>? headers = null, double timeout = 30)
        {
            Bytes.Add(url);
            var version = url.Split("/download/v")[1].Split('/')[0];
            var feed = "{\"Assets\":[{\"PackageId\":\"626Labs.Sanduhr\",\"Version\":\"" + version + "\",\"Type\":\"Full\","
                + "\"FileName\":\"626Labs.Sanduhr-" + version + "-full.nupkg\",\"SHA1\":\"00\",\"SHA256\":\"00\",\"Size\":1}]}";
            return Task.FromResult(Encoding.UTF8.GetBytes(feed));
        }

        public Task DownloadFile(string url, string targetFile, Action<int> progress, IDictionary<string, string>? headers = null,
            double timeout = 30, CancellationToken cancelToken = default) => throw new NotSupportedException();
    }
}
