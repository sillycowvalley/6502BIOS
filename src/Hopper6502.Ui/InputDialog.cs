using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;

namespace Hopper6502;

/// <summary>A small dialog asking for one line of text (Go To Line, the applet's arguments).</summary>
public sealed class InputDialog : HostedView
{
    private readonly TextBox box;
    private string? answer;

    private InputDialog(string title, string prompt, string initial)
    {
        Title = title;
        OpenSize = new Avalonia.Size(340, double.NaN);
        Resizable = false;
        box = new TextBox { Text = initial };
        var ok = new Button { Content = "OK", MinWidth = 80, IsDefault = true };
        var cancel = new Button { Content = "Cancel", MinWidth = 80, IsCancel = true };
        ok.Click += (_, _) => { answer = box.Text ?? ""; RequestClose(); };
        cancel.Click += (_, _) => RequestClose();
        box.KeyDown += (_, e) =>
        {
            if (e.Key == Key.Enter) { answer = box.Text ?? ""; RequestClose(); e.Handled = true; }
        };
        Content = new StackPanel
        {
            Margin = new Avalonia.Thickness(16),
            Spacing = 10,
            Children =
            {
                new TextBlock { Text = prompt },
                box,
                new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6, HorizontalAlignment = HorizontalAlignment.Right, Children = { ok, cancel } },
            },
        };
    }

    protected override void Opened() => Avalonia.Threading.Dispatcher.UIThread.Post(() => { box.Focus(); box.SelectAll(); });

    /// <summary>Shows the question; returns the text typed, or null if cancelled.</summary>
    public static async Task<string?> Ask(string title, string prompt, string initial = "")
    {
        var dialog = new InputDialog(title, prompt, initial);
        await Host.Platform.Windows.ShowDialogAsync(dialog);
        return dialog.answer;
    }
}
