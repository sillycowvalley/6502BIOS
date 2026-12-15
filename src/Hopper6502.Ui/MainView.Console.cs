using Avalonia.Controls;
using Avalonia.Interactivity;

namespace Hopper6502;

/// <summary>The console's View menu items, as Reggie Terminal's View menu has them: phosphor, text size, Full Client Area, Reggie mode.</summary>
public partial class MainView
{
    private ConsoleTools consoleTools = null!;

    /// <summary>The settings' look on both consoles (the emulator's and the Real Board Console's).</summary>
    private void ApplyConsoleLook()
    {
        foreach (var view in new[] { Terminal, RealBoard.Terminal })
        {
            view.Scale = Settings.ConsoleScale;
            view.Phosphor = Settings.ConsolePhosphor;
        }
        PhosphorGreenMenu.IsChecked = Settings.ConsolePhosphor == Phosphor.Green;
        PhosphorAmberMenu.IsChecked = Settings.ConsolePhosphor == Phosphor.Amber;
        PhosphorWhiteMenu.IsChecked = Settings.ConsolePhosphor == Phosphor.White;
        ShowFullClientArea(Settings.ConsoleFullClientArea);
    }

    private void OnConsoleLarger(object? sender, RoutedEventArgs e) => SetConsoleScale(Settings.ConsoleScale + 1);

    private void OnConsoleSmaller(object? sender, RoutedEventArgs e) => SetConsoleScale(Settings.ConsoleScale - 1);

    private void SetConsoleScale(int scale)
    {
        Settings.ConsoleScale = Math.Clamp(scale, TerminalView.MinScale, TerminalView.MaxScale);
        ApplyConsoleLook();
        SavedSettings.Save();
    }

    private void OnPhosphor(object? sender, RoutedEventArgs e)
    {
        if (sender is MenuItem { Tag: string name } && Enum.TryParse(name, out Phosphor phosphor)) Settings.ConsolePhosphor = phosphor;
        ApplyConsoleLook();
        SavedSettings.Save();
    }

    private void OnFullClientArea(object? sender, RoutedEventArgs e)
    {
        Settings.ConsoleFullClientArea = !Settings.ConsoleFullClientArea;
        ShowFullClientArea(Settings.ConsoleFullClientArea);
        SavedSettings.Save();
        (RealBoard.IsVisible ? RealBoard.Terminal : Terminal).Focus();
    }

    private GridLength savedBottom;
    private object? savedHeader;

    /// <summary>
    /// The window holds the console and the menu bar, and nothing else: no sources, messages, panes,
    /// status bar or notes. The menu stays, as View → Console Full Client Area is the way back (F12 is the IDE's).
    /// </summary>
    private void ShowFullClientArea(bool full)
    {
        bool shown = !StatusBar.IsVisible;
        if (full == shown) return;
        StatusBar.IsVisible = SourceGroup.IsVisible = BottomGrid.IsVisible = RowSplitter.IsVisible = !full;
        ConsoleNote.IsVisible = !full;
        Terminal.ShowStatus = !full;
        if (full)
        {
            savedBottom = MainGrid.RowDefinitions[2].Height;
            MainGrid.RowDefinitions[2].Height = new GridLength(0);
            savedHeader = ConsoleGroup.Header;
            ConsoleGroup.Header = null;
            ConsoleGroup.Classes.Remove("group");
            MainGrid.Margin = new Avalonia.Thickness(0);
        }
        else
        {
            MainGrid.RowDefinitions[2].Height = savedBottom;
            ConsoleGroup.Header = savedHeader;
            ConsoleGroup.Classes.Add("group");
            MainGrid.Margin = new Avalonia.Thickness(8, 6, 8, 4);
        }
    }

    private void OnReggieMode(object? sender, RoutedEventArgs e)
    {
        var view = RealBoard.IsVisible ? RealBoard.Terminal : Terminal;
        view.Model.SetExtended(!view.Model.Extended);
        view.Refresh();
    }

    private void OnClearConsole(object? sender, RoutedEventArgs e) => (RealBoard.IsVisible ? RealBoard.Terminal : Terminal).ClearScreen();
}
