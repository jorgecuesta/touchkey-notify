using Windows.Storage;

namespace TouchkeyNotify;

// Per-user settings, stored in the package's LocalSettings.
public static class Settings
{
    public static readonly string[] Scenarios = ["alarm", "reminder"];

    // Value stored = toast <audio src>, or "silent". Looping sounds repeat until
    // the notification is removed, i.e. until gpg is done.
    public static readonly (string Value, string Label)[] Sounds =
    [
        .. Enumerable.Range(1, 10).Select(i => (Looping("Alarm", i), $"Alarm {i} (repeats)")),
        .. Enumerable.Range(1, 10).Select(i => (Looping("Call", i), $"Call {i} (repeats)")),
        ("ms-winsoundevent:Notification.Default", "Default (once)"),
        ("ms-winsoundevent:Notification.Reminder", "Reminder (once)"),
        ("ms-winsoundevent:Notification.IM", "Instant message (once)"),
        ("ms-winsoundevent:Notification.Mail", "Mail (once)"),
        ("ms-winsoundevent:Notification.SMS", "SMS (once)"),
        ("silent", "Silent"),
    ];

    private static string Looping(string kind, int i) =>
        $"ms-winsoundevent:Notification.Looping.{kind}{(i == 1 ? "" : i.ToString())}";

    public static string Scenario
    {
        get => Read("scenario", Scenarios, "alarm");
        set => Write("scenario", value, Scenarios);
    }

    public static string Sound
    {
        get => Read("sound", Sounds.Select(s => s.Value).ToArray(), Sounds[0].Value);
        set => Write("sound", value, Sounds.Select(s => s.Value).ToArray());
    }

    private static string Read(string key, string[] allowed, string fallback)
    {
        try
        {
            return ApplicationData.Current.LocalSettings.Values[key] is string s && allowed.Contains(s) ? s : fallback;
        }
        catch (InvalidOperationException)
        {
            return fallback; // running without package identity, e.g. a raw build
        }
    }

    private static void Write(string key, string value, string[] allowed)
    {
        if (allowed.Contains(value)) ApplicationData.Current.LocalSettings.Values[key] = value;
    }
}
