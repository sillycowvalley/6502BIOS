using Avalonia.Controls;
using Avalonia.Layout;

namespace Hopper6502;

public enum SaveChangesAnswer { Save, DontSave, Cancel }

/// <summary>The "save your changes?" question, as Notepad asks it.</summary>
public sealed class SaveChangesDialog : HostedView
{
    private SaveChangesAnswer answer = SaveChangesAnswer.Cancel;

    private SaveChangesDialog(string name, bool discardOnly, string? question)
    {
        Title = "Hopper 6502 IDE";
        OpenSize = new Avalonia.Size(380, double.NaN);
        Resizable = false;
        var buttons = new StackPanel { Orientation = Orientation.Horizontal, Spacing = 6, HorizontalAlignment = HorizontalAlignment.Right };
        void Add(string text, SaveChangesAnswer result, bool isDefault = false)
        {
            var b = new Button { Content = text, MinWidth = 80, IsDefault = isDefault, IsCancel = result == SaveChangesAnswer.Cancel };
            b.Click += (_, _) => { answer = result; RequestClose(); };
            buttons.Children.Add(b);
        }
        if (discardOnly)
        {
            Add(question != null ? "Yes" : "Discard edits", SaveChangesAnswer.DontSave, true);
        }
        else
        {
            Add("Save", SaveChangesAnswer.Save, true);
            Add("Don't save", SaveChangesAnswer.DontSave);
        }
        Add("Cancel", SaveChangesAnswer.Cancel);
        Content = new StackPanel
        {
            Margin = new Avalonia.Thickness(16),
            Spacing = 16,
            Children =
            {
                new TextBlock
                {
                    Text = question ?? (discardOnly
                        ? $"Throw away your unsaved edits to {name} and go back to the saved file?"
                        : $"Save your changes to {name}?"),
                    TextWrapping = Avalonia.Media.TextWrapping.Wrap,
                },
                buttons,
            },
        };
    }

    /// <summary>Asks about unsaved edits to the named file. With discardOnly, offers only to throw them away; a question replaces the wording.</summary>
    public static async Task<SaveChangesAnswer> Ask(string name, bool discardOnly = false, string? question = null)
    {
        var dialog = new SaveChangesDialog(name, discardOnly, question);
        await Host.Platform.Windows.ShowDialogAsync(dialog);
        return dialog.answer;
    }
}
