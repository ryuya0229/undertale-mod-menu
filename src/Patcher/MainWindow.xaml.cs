using System;
using System.IO;
using System.Threading.Tasks;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Microsoft.Win32;

namespace UndertaleModMenu.Patcher;

public partial class MainWindow : Window
{
    private bool _busy;

    public MainWindow()
    {
        InitializeComponent();

        var auto = TryFindDataWin();
        if (auto != null)
        {
            DataWinPathBox.Text = auto;
            Log("Auto-detected data.win: " + auto, LogLevel.Success);
            Log("A .bak copy is created on first install so Restore always works.", LogLevel.Info);
        }
        else
        {
            Log("Couldn't auto-find Undertale. Drop data.win onto the path box, or click Browse.", LogLevel.Info);
            Log("A .bak copy is created on first install so Restore always works.", LogLevel.Info);
        }
    }

    // Undertale's Steam install is almost always one of these. Try the
    // standard 64-bit and 32-bit Program Files roots (drive-agnostic via
    // SpecialFolder so it still works if Windows is on D:, etc.), then the
    // literal C:\ paths as a last resort.
    private static string? TryFindDataWin()
    {
        var roots = new[]
        {
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86),
            Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles),
            @"C:\Program Files (x86)",
            @"C:\Program Files"
        };

        foreach (var root in roots)
        {
            if (string.IsNullOrEmpty(root)) continue;
            try
            {
                var candidate = Path.Combine(root, "Steam", "steamapps", "common", "Undertale", "data.win");
                if (File.Exists(candidate)) return Path.GetFullPath(candidate);
            }
            catch
            {
                // Ignore malformed roots and keep probing the rest.
            }
        }
        return null;
    }

    private void BrowseButton_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new OpenFileDialog
        {
            Filter = "GameMaker data files (*.win)|*.win|All files (*.*)|*.*",
            Title = "Select Undertale's data.win"
        };
        if (dlg.ShowDialog(this) == true)
        {
            DataWinPathBox.Text = dlg.FileName;
        }
    }

    private void DataWinPathBox_PreviewDragOver(object sender, DragEventArgs e)
    {
        e.Effects = e.Data.GetDataPresent(DataFormats.FileDrop) ? DragDropEffects.Copy : DragDropEffects.None;
        e.Handled = true;
    }

    private void DataWinPathBox_Drop(object sender, DragEventArgs e)
    {
        if (e.Data.GetDataPresent(DataFormats.FileDrop) &&
            e.Data.GetData(DataFormats.FileDrop) is string[] paths && paths.Length > 0)
        {
            DataWinPathBox.Text = paths[0];
        }
    }

    private async void InstallButton_Click(object sender, RoutedEventArgs e)
    {
        if (_busy) return;
        var path = DataWinPathBox.Text?.Trim();
        if (string.IsNullOrEmpty(path) || !File.Exists(path))
        {
            Log("Pick a valid data.win first.", LogLevel.Error);
            return;
        }

        SetBusy(true, "Installing...");
        try
        {
            await Task.Run(() => ModInjector.Install(path, msg => Dispatcher.Invoke(() => Log(msg, LogLevel.Info))));
            ProgressBar.Value = 100;
            Log("Install complete. Launch Undertale and press INSERT.", LogLevel.Success);
            StatusText.Text = "Installed";
        }
        catch (Exception ex)
        {
            Log("Install failed: " + ex.Message, LogLevel.Error);
            Log(ex.ToString(), LogLevel.Error);
            StatusText.Text = "Install failed";
        }
        finally
        {
            SetBusy(false, StatusText.Text);
        }
    }

    private async void UninstallButton_Click(object sender, RoutedEventArgs e)
    {
        if (_busy) return;
        var path = DataWinPathBox.Text?.Trim();
        if (string.IsNullOrEmpty(path))
        {
            Log("Pick the data.win you previously patched.", LogLevel.Error);
            return;
        }

        SetBusy(true, "Restoring...");
        try
        {
            await Task.Run(() => ModInjector.Restore(path, msg => Dispatcher.Invoke(() => Log(msg, LogLevel.Info))));
            ProgressBar.Value = 100;
            Log("Restore complete.", LogLevel.Success);
            StatusText.Text = "Restored";
        }
        catch (Exception ex)
        {
            Log("Restore failed: " + ex.Message, LogLevel.Error);
            StatusText.Text = "Restore failed";
        }
        finally
        {
            SetBusy(false, StatusText.Text);
        }
    }

    private void ClearLogButton_Click(object sender, RoutedEventArgs e)
    {
        LogText.Text = string.Empty;
    }

    private void SetBusy(bool busy, string status)
    {
        _busy = busy;
        InstallButton.IsEnabled = !busy;
        UninstallButton.IsEnabled = !busy;
        StatusText.Text = status;
        if (busy)
        {
            ProgressBar.Visibility = Visibility.Visible;
            ProgressBar.Value = 0;
        }
        // When not busy the bar is left showing its final fill (100% on
        // success, partial on failure) as completion feedback; the next
        // operation resets it to 0.
    }

    private enum LogLevel { Info, Success, Error }

    private void Log(string message, LogLevel level)
    {
        var prefix = level switch
        {
            LogLevel.Success => "[ok]  ",
            LogLevel.Error   => "[err] ",
            _                => "      "
        };
        LogText.Text += prefix + message + "\n";
        LogScroll.ScrollToBottom();

        // Each injector step logs a line — nudge the bar so it visibly
        // fills as the patch is written. Capped below 100; the success
        // handlers set it to 100 explicitly.
        if (_busy && ProgressBar.Value < 92)
            ProgressBar.Value += 12;
    }
}
