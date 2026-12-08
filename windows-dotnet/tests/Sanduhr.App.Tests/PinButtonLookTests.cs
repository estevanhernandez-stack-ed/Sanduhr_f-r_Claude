using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using Sanduhr.Core;

namespace Sanduhr.App.Tests;

/// <summary>
/// Keep on top used to change only the pin's tooltip, so pinned and unpinned looked the same in a strip that is dim at
/// rest. While pinned, an accent chip sits behind the glyph and the button reports On to screen readers.
/// </summary>
[Collection("SettingsWindow")]
public sealed class PinButtonLookTests : AppWindowFixture
{
    [Fact]
    public void The_pin_shows_its_chip_and_reports_on_only_while_pinned() => AppHost.Run(() =>
    {
        var widget = DemoWidget();
        widget.Pinned = false;
        var window = new MainWindow { DataContext = widget };
        OffScreen(window);
        window.Show();
        try
        {
            var pin = (Button)window.FindName("PinButton");
            var chip = (FrameworkElement)window.FindName("PinChip");
            Assert.NotNull(pin);
            Assert.NotNull(chip);
            Assert.Equal(SettingsNames.KeepWidgetOnTop, AutomationProperties.GetName(pin));

            foreach (var pinned in new[] { true, false, true })
            {
                widget.Pinned = pinned;
                window.UpdateLayout();

                Assert.Equal(pinned ? Visibility.Visible : Visibility.Hidden, chip.Visibility);
                Assert.Equal(pinned ? "On" : "Off", AutomationProperties.GetItemStatus(pin));
                Assert.Contains(pinned ? "(on, click to turn off)" : "(off, click to turn on)", (string)pin.ToolTip);
            }
        }
        finally { window.Close(); }
    });
}
