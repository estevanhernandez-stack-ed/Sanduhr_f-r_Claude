using System.Text;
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

    /// <summary>A source file that is not valid UTF-8 is read in the system code page by the compiler, and every UTF-8 string
    /// literal in it comes out as mojibake. A text tool that writes in the system code page makes exactly such a file.</summary>
    [Fact]
    public void Every_source_file_is_valid_UTF8()
    {
        var src = Path.GetDirectoryName(AppDir())!;
        var strict = new UTF8Encoding(encoderShouldEmitUTF8Identifier: false, throwOnInvalidBytes: true);
        var bad = new List<string>();
        foreach (var file in new[] { "*.cs", "*.xaml" }.SelectMany(p => Directory.EnumerateFiles(src, p, SearchOption.AllDirectories)))
        {
            if (file.Contains(Path.DirectorySeparatorChar + "obj" + Path.DirectorySeparatorChar)
                || file.Contains(Path.DirectorySeparatorChar + "bin" + Path.DirectorySeparatorChar)) continue;
            try { strict.GetString(File.ReadAllBytes(file)); }
            catch (DecoderFallbackException) { bad.Add(Path.GetRelativePath(src, file)); }
        }
        Assert.True(bad.Count == 0, "Not valid UTF-8: " + string.Join(", ", bad));
    }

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

    [Fact]
    public void Every_window_has_a_name_that_says_what_it_is()
    {
        var bad = new List<string>();
        foreach (var file in Files("*.xaml"))
        {
            var xaml = File.ReadAllText(file);
            if (!Regex.IsMatch(xaml, @"^\s*<Window\b", RegexOptions.Multiline)) continue;
            var root = xaml[..(xaml.IndexOf('>') + 1)];
            var title = Regex.Match(root, "\\sTitle=\"([^\"]*)\"").Groups[1].Value;
            var behind = file + ".cs";
            // A statement of its own (`Title = x;` or `this.Title = x;` on one line ending in a semicolon), never an initializer on some other object, and never the bare app name.
            bool setInCode = File.Exists(behind) && Regex.Matches(Code(behind), @"^[ \t]*(?:this\.)?Title[ \t]*=(?!=)[ \t]*(?<v>[^;\r\n]*);[ \t]*\r?$", RegexOptions.Multiline)
                .Any(m => m.Groups["v"].Value.Trim() != "\"Sanduhr\"");
            if ((title.Length == 0 || title == "Sanduhr") && !setInCode)
                bad.Add($"{Rel(file)}: the window's Title is \"{title}\" and its code never sets one");
            // A client is told the window's AutomationProperties.Name first and its Title only when that is empty, so a literal
            // name on the root that differs from the literal Title hides the Title (and a generic one is shared by dialogs).
            var rootName = Regex.Match(root, "\\sAutomationProperties\\.Name=\"([^\"]*)\"").Groups[1];
            if (rootName.Success && !rootName.Value.StartsWith('{') && rootName.Value != title)
                bad.Add($"{Rel(file)}: the root's AutomationProperties.Name is \"{rootName.Value}\" but its Title is \"{title}\"; drop the root name so a client hears the Title");
        }
        Assert.True(bad.Count == 0, Environment.NewLine + string.Join(Environment.NewLine, bad));
    }

    [Fact]
    public void No_two_windows_share_a_literal_name()
    {
        var titles = new List<(string Title, string File)>();
        foreach (var file in Files("*.xaml"))
        {
            var xaml = File.ReadAllText(file);
            if (!Regex.IsMatch(xaml, @"^\s*<Window\b", RegexOptions.Multiline)) continue;
            var root = xaml[..(xaml.IndexOf('>') + 1)];
            var m = Regex.Match(root, "\\sTitle=\"([^\"]*)\"");
            if (m.Success && m.Groups[1].Value.Length > 0 && !m.Groups[1].Value.StartsWith('{'))
                titles.Add((m.Groups[1].Value, Rel(file)));
        }
        var dupes = titles.GroupBy(t => t.Title).Where(g => g.Count() > 1)
            .Select(g => $"\"{g.Key}\": {string.Join(", ", g.Select(t => t.File))}").ToList();
        Assert.True(dupes.Count == 0, Environment.NewLine + string.Join(Environment.NewLine, dupes));
    }

    [Fact]
    public void No_plain_checkbox_radio_or_toggle_button_acts_through_a_command()
    {
        // UI Automation's Toggle and Select change the value and never run a Command, so such a control does nothing for a
        // screen reader or an agent. Use controls:CommandCheckBox or controls:CommandToggleButton, or act on the value.
        var bad = new List<string>();
        foreach (var file in Files("*.xaml"))
        {
            var xaml = Regex.Replace(File.ReadAllText(file), "<!--.*?-->", "", RegexOptions.Singleline);
            foreach (Match m in Regex.Matches(xaml, @"<(CheckBox|RadioButton|ToggleButton)\b[^>]*>", RegexOptions.Singleline))
                if (Regex.IsMatch(m.Value, @"\sCommand\s*="))
                    bad.Add($"{Rel(file)}: <{m.Groups[1].Value}> with a Command");
        }
        Assert.True(bad.Count == 0, Environment.NewLine + string.Join(Environment.NewLine, bad));
    }
}
