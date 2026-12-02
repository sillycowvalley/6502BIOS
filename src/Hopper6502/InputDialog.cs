using Avalonia.Controls;
using Avalonia.Input;
using Avalonia.Layout;

namespace Hopper6502;

/// <summary>A small dialog asking for one line of text (Go To Line, the memory view's address).</summary>
public static class InputDialog
{
    /// <summary>Shows the question; returns the text typed, or null if cancelled.</summary>
    public static async Task<string?> Ask(Window owner, string title, string prompt, string initial = "")
    {
        string? answer = null;
        var dialog = new Window
        {
            Title = title,
            Width = 340,
            SizeToContent = SizeToContent.Height,
            CanResize = false,
            WindowStartupLocation = WindowStartupLocation.CenterOwner,
            ShowInTaskbar = false,
        };
        var box = new TextBox { Text = initial };
        var ok = new Button { Content = "OK", MinWidth = 80, IsDefault = true };
        var cancel = new Button { Content = "Cancel", MinWidth = 80, IsCancel = true };
        ok.Click += (_, _) => { answer = box.Text ?? ""; dialog.Close(); };
        cancel.Click += (_, _) => dialog.Close();
        box.KeyDown += (_, e) =>
        {
            if (e.Key == Key.Enter) { answer = box.Text ?? ""; dialog.Close(); e.Handled = true; }
        };
        dialog.Content = new StackPanel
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
        dialog.Opened += (_, _) => { box.Focus(); box.SelectAll(); };
        await dialog.ShowDialog(owner);
        return answer;
    }
}
