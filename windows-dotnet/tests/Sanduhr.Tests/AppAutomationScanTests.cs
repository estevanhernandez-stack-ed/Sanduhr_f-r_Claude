using System.Text.RegularExpressions;

namespace Sanduhr.Tests;

/// <summary>5.0 spec 6, section 6: guards that read the App's source, so a UI Automation client is never left without a way in.</summary>
public sealed class AppAutomationScanTests
{
    private static string AppDir()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir is not null && !File.Exists(Path.Combine(dir.FullName, "src", "Sanduhr.App", "Package.appxmanifest")))
            dir = dir.Parent;
        Assert.NotNull(dir);
        return Path.Combine(dir!.FullName, "src", "Sanduhr.App");
    }

    private static IEnumerable<string> Files(string pattern) =>
        Directory.EnumerateFiles(AppDir(), pattern, SearchOption.AllDirectories)
            .Where(f => !f.Contains(Path.DirectorySeparatorChar + "obj" + Path.DirectorySeparatorChar)
                        && !f.Contains(Path.DirectorySeparatorChar + "bin" + Path.DirectorySeparatorChar));

    private static string Rel(string file) => Path.GetRelativePath(AppDir(), file);

    /// <summary>Source with // comments and XML doc lines removed, so a comment may mention ShowDialog.</summary>
    private static string Code(string file) =>
        string.Join("\n", File.ReadAllLines(file).Where(l => !l.TrimStart().StartsWith("//", StringComparison.Ordinal)));

    [Fact]
    public void Every_modal_window_opens_through_Modal()
    {
        var bad = new List<string>();
        foreach (var file in Files("*.cs"))
        {
            if (Rel(file) == Path.Combine("Views", "Modal.cs")) continue;
            var code = Code(file);
            if (Regex.IsMatch(code, @"\.ShowDialog\s*\(")) bad.Add($"{Rel(file)}: ShowDialog( outside Modal");
            if (Regex.IsMatch(code, @"\bMessageBox\.Show\s*\(")) bad.Add($"{Rel(file)}: MessageBox.Show(");
        }
        Assert.True(bad.Count == 0, Environment.NewLine + string.Join(Environment.NewLine, bad));
    }
}
