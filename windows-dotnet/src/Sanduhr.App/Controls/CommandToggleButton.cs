using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls.Primitives;
using System.Windows.Threading;

namespace Sanduhr.App.Controls;

/// <summary>A toggle button whose action is its <c>Command</c>: UI Automation's Toggle posts a click, so the command runs
/// (see <see cref="CommandCheckBox"/>).</summary>
public class CommandToggleButton : ToggleButton
{
    protected override AutomationPeer OnCreateAutomationPeer() => new Peer(this);

    private void ClickAsAClient() { if (IsEnabled) OnClick(); }

    private sealed class Peer(CommandToggleButton owner) : ToggleButtonAutomationPeer(owner), IToggleProvider
    {
        void IToggleProvider.Toggle()
        {
            if (!IsEnabled()) throw new ElementNotEnabledException();
            owner.Dispatcher.BeginInvoke(DispatcherPriority.Input, new Action(owner.ClickAsAClient));
        }

        ToggleState IToggleProvider.ToggleState => owner.IsChecked switch
        {
            true => ToggleState.On,
            false => ToggleState.Off,
            _ => ToggleState.Indeterminate,
        };
    }
}
