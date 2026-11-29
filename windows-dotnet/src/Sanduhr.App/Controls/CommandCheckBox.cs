using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Automation.Provider;
using System.Windows.Controls;
using System.Windows.Threading;

namespace Sanduhr.App.Controls;

/// <summary>
/// A check box whose action is its <c>Command</c> (its <c>IsChecked</c> is bound one way). A stock check box gives UI Automation
/// only Toggle, and Toggle flips the box without running the command, so a screen reader or an agent could not use it. Here Toggle
/// posts a click, as a button's Invoke does: the box toggles, the command runs, and a question the command asks cannot hold the
/// client's call (5.0 spec 6).
/// </summary>
public class CommandCheckBox : CheckBox
{
    protected override AutomationPeer OnCreateAutomationPeer() => new Peer(this);

    private void ClickAsAClient() { if (IsEnabled) OnClick(); }

    private sealed class Peer(CommandCheckBox owner) : CheckBoxAutomationPeer(owner), IToggleProvider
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
