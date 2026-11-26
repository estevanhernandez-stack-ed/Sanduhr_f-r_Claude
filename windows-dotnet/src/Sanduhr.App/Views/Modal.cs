using System.Windows;
using System.Windows.Threading;

namespace Sanduhr.App.Views;

/// <summary>
/// The one door for modal windows (5.0 spec 6). A modal window opened inside a control's own value change holds a UI Automation
/// client in its Toggle, Select or SetValue call until the window closes, so a screen reader or an agent never reaches the window's
/// buttons. WPF posts a button's Invoke, so a question asked from a click is safe; a question asked from a change goes through
/// <see cref="AfterChange"/>. Every ShowDialog in the app is here, and AppAutomationScanTests refuses one anywhere else.
/// </summary>
internal static class Modal
{
    /// <summary>Tests set this: it is called in place of the window's ShowDialog, and its answer is the dialog's.</summary>
    internal static Func<Window, bool?>? Opener { get; set; }

    /// <summary>Tests set this: it is called in place of a file or folder picker.</summary>
    internal static Func<Microsoft.Win32.CommonDialog, bool?>? Picker { get; set; }

    /// <summary>Shows <paramref name="window"/> modally and returns its DialogResult.</summary>
    public static bool? Show(Window window) => Opener is { } open ? open(window) : window.ShowDialog();

    /// <summary>Shows a file or folder picker, over <paramref name="owner"/> when there is one.</summary>
    public static bool? Pick(Microsoft.Win32.CommonDialog dialog, Window? owner = null) =>
        Picker is { } pick ? pick(dialog) : owner is null ? dialog.ShowDialog() : dialog.ShowDialog(owner);

    /// <summary>Runs <paramref name="ask"/> once the value change being handled has returned to the dispatcher. A handler that
    /// must ask a question calls this instead of asking, and <paramref name="ask"/> checks that the question still stands.</summary>
    public static void AfterChange(Action ask) => Dispatcher.CurrentDispatcher.BeginInvoke(DispatcherPriority.Normal, ask);
}
