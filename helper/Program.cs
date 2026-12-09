namespace TouchkeyNotify;

// Entry point.
//   TouchkeyNotify.exe notify [--op sign|decrypt|fetch|push] [--scenario alarm|reminder] [--context TEXT]
//       Show the toast, keep it until stdin reaches EOF, remove it, exit.
//       The WSL wrappers hold stdin open exactly as long as gpg or ssh runs.
//   TouchkeyNotify.exe            (e.g. opened from Start)
//       Open the settings window.
public static class Program
{
    [STAThread]
    public static int Main(string[] args)
    {
        if (args.Length > 0 && args[0] == "notify")
        {
            string op = Option(args, "--op") ?? "sign";
            string scenario = Option(args, "--scenario") ?? Settings.Scenario;
            string context = Option(args, "--context") ?? "";
            try
            {
                Notifier.ShowUntilStdinCloses(op, scenario, Settings.Sound, context);
                return 0;
            }
            catch (Exception)
            {
                // No notification (e.g. notifications turned off). gpg is not
                // affected: the wrapper ignores the helper's exit status.
                return 1;
            }
        }

        // Fluent theme that follows the Windows light/dark setting.
        var app = new System.Windows.Application { ThemeMode = System.Windows.ThemeMode.System };
        return app.Run(new SettingsWindow());
    }

    private static string? Option(string[] args, string name)
    {
        int i = Array.IndexOf(args, name);
        return i >= 0 && i + 1 < args.Length ? args[i + 1] : null;
    }
}
