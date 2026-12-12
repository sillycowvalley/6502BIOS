using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Interactivity;
using Avalonia.Controls.ApplicationLifetimes;

namespace Hopper6502;

/// <summary>
/// A window on Windows for one of the IDE's other screens (Board Files, Profile, Quick
/// Reference, the dialogs): it takes the screen's title and size and closes when the screen asks.
/// </summary>
public sealed class HostWindow : Window
{
    public HostWindow(HostedView view)
    {
        Title = view.Title;
        Content = view;
        CanResize = view.Resizable;
        MinWidth = view.MinimumSize.Width;
        MinHeight = view.MinimumSize.Height;
        Width = view.OpenSize.Width;
        if (double.IsNaN(view.OpenSize.Height)) SizeToContent = SizeToContent.Height;
        else Height = view.OpenSize.Height;
        if (view.Borderless) SystemDecorations = SystemDecorations.None;
        ShowInTaskbar = false;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        view.CloseRequested += Close;
        view.ActivateRequested += Activate;
        Opened += (_, _) => view.OnHostOpened();
        Closed += (_, _) =>
        {
            view.CloseRequested -= Close;
            view.ActivateRequested -= Activate;
            view.OnHostClosed();
        };
    }
}

/// <summary>The IDE's other windows on Windows: real windows, owned by the main window.</summary>
public sealed class DesktopWindows : IWindows
{
    private static IClassicDesktopStyleApplicationLifetime? Desktop =>
        Avalonia.Application.Current?.ApplicationLifetime as IClassicDesktopStyleApplicationLifetime;

    /// <summary>The window a dialog belongs to: the active one, else the main window.</summary>
    private static Window? Owner => Desktop?.Windows.LastOrDefault(w => w.IsActive) ?? Desktop?.MainWindow ?? Fallback;

    /// <summary>The owner when there is no desktop lifetime (the tests' headless windows).</summary>
    public static Window? Fallback { get; set; }

    /// <summary>The IDE's main screen, which takes the command keys pressed in the other windows.</summary>
    public static MainView? MainView { get; set; }

    public async Task ShowDialogAsync(HostedView content)
    {
        var window = new HostWindow(content);
        if (Owner is { } owner) await window.ShowDialog(owner);
        else
        {
            var closed = new TaskCompletionSource();
            window.Closed += (_, _) => closed.TrySetResult();
            window.Show();
            await closed.Task;
        }
    }

    public void Show(HostedView content)
    {
        var window = new HostWindow(content);
        var owner = Desktop?.MainWindow ?? Fallback;
        // F7, F5 and the other command keys work in this window too (the main view decides)
        if (MainView is { } main)
            window.AddHandler(InputElement.KeyDownEvent, main.OnOtherWindowKeyDown, RoutingStrategies.Tunnel);
        if (owner != null) window.Show(owner);
        else window.Show();
    }
}
