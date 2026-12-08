using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace TouchkeyNotify;

// Minimal settings: notification style, sound, a preview button and Save. Built in code
// to keep the project free of XAML resources. Light/dark follows Windows.
public sealed class SettingsWindow : Window
{
    public SettingsWindow()
    {
        Title = "Touchkey Notify";
        Width = 460;
        SizeToContent = SizeToContent.Height;
        ResizeMode = ResizeMode.NoResize;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        // The package logo sits next to the exe in the MSIX layout.
        var logo = Path.Combine(AppContext.BaseDirectory, "Assets", "Square44x44Logo.png");
        if (File.Exists(logo)) Icon = BitmapFrame.Create(new Uri(logo));

        var panel = new StackPanel { Margin = new Thickness(24) };
        status = new TextBlock { Opacity = 0.7, TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
        panel.Children.Add(new TextBlock
        {
            Text = "Shows a notification while gpg waits for you to touch your security key. "
                 + "The notification stays exactly as long as gpg waits.",
            TextWrapping = TextWrapping.Wrap,
            Margin = new Thickness(0, 0, 0, 20),
        });

        // Choices stay pending until Save; the play button previews the pending choice.
        var scenario = Settings.Scenario;
        var soundValue = Settings.Sound;

        panel.Children.Add(Heading("Notification style"));
        foreach (var (value, label) in new[]
        {
            ("alarm", "Alarm: shows even with Do Not Disturb on"),
            ("reminder", "Reminder: also shows with Do Not Disturb on, lower priority"),
        })
        {
            var radio = new RadioButton
            {
                Content = new TextBlock { Text = label, TextWrapping = TextWrapping.Wrap },
                GroupName = "scenario",
                IsChecked = scenario == value,
                Margin = new Thickness(0, 6, 0, 0),
            };
            radio.Checked += (_, _) => { scenario = value; Changed(); };
            panel.Children.Add(radio);
        }

        panel.Children.Add(Heading("Sound", top: 20));
        var sound = new ComboBox
        {
            ItemsSource = Settings.Sounds.Select(s => s.Label).ToList(),
            SelectedIndex = Array.FindIndex(Settings.Sounds, s => s.Value == soundValue),
        };
        sound.SelectionChanged += (_, _) =>
        {
            if (sound.SelectedIndex < 0) return;
            soundValue = Settings.Sounds[sound.SelectedIndex].Value;
            Changed();
        };

        var icons = new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets");
        const string Play = "\uE768", Stop = "\uE71A";
        var test = new Button { Content = Play, FontFamily = icons, ToolTip = "Test notification (6 s)", Margin = new Thickness(8, 0, 0, 0) };
        // While a test toast is up the button stops it instead of being disabled.
        CancellationTokenSource? running = null;
        test.Click += async (_, _) =>
        {
            if (running is not null) { running.Cancel(); return; }
            try { Notifier.Show("sign", scenario, soundValue, "test notification"); }
            catch (Exception e) { status.Text = $"Could not show the notification: {e.Message}"; return; }
            running = new CancellationTokenSource();
            test.Content = Stop;
            try { await Task.Delay(TimeSpan.FromSeconds(6), running.Token); }
            catch (TaskCanceledException) { }
            Notifier.Remove();
            running = null;
            test.Content = Play;
        };

        var soundRow = new DockPanel { Margin = new Thickness(0, 6, 0, 0) };
        DockPanel.SetDock(test, Dock.Right);
        soundRow.Children.Add(test);
        soundRow.Children.Add(sound);
        panel.Children.Add(soundRow);

        save = new Button { Content = "Save", IsEnabled = false, MinWidth = 90 };
        save.Click += (_, _) => Save(scenario, soundValue);
        var footer = new DockPanel { Margin = new Thickness(0, 24, 0, 0) };
        DockPanel.SetDock(save, Dock.Right);
        footer.Children.Add(save);
        footer.Children.Add(status);
        panel.Children.Add(footer);
        Content = panel;

        Closing += (_, e) =>
        {
            if (!save.IsEnabled) return;
            var answer = MessageBox.Show(this, "Save your changes?", Title, MessageBoxButton.YesNoCancel);
            if (answer == MessageBoxResult.Cancel) e.Cancel = true;
            else if (answer == MessageBoxResult.Yes) e.Cancel = !Save(scenario, soundValue);
        };
        // A test toast loops its sound: never leave it behind when the window closes.
        Closed += (_, _) =>
        {
            if (running is null) return;
            running.Cancel();
            Notifier.Remove();
        };
    }

    private bool Save(string scenario, string sound)
    {
        try
        {
            Settings.Scenario = scenario;
            Settings.Sound = sound;
        }
        catch (Exception)
        {
            status.Text = "Settings could not be saved (they need the installed app).";
            return false;
        }
        save.IsEnabled = false;
        status.Text = $"Saved at {DateTime.Now:HH:mm:ss}. Applies to the next notification.";
        return true;
    }

    private readonly Button save;
    private readonly TextBlock status;

    private void Changed()
    {
        save.IsEnabled = true;
        status.Text = "Unsaved changes.";
    }

    private static TextBlock Heading(string text, double top = 0) =>
        new() { Text = text, FontWeight = FontWeights.SemiBold, Margin = new Thickness(0, top, 0, 0) };
}
