using System.IO;
using Windows.Data.Xml.Dom;
using Windows.UI.Notifications;

namespace TouchkeyNotify;

public static class Notifier
{
    // One tag per helper process, so overlapping gpg calls never remove each
    // other's notification.
    private static readonly string Tag = Environment.ProcessId.ToString();
    private const string Group = "gpg";

    // "alarm" and "reminder" stay on screen until removed and were measured to
    // show while Windows Do Not Disturb is on.
    public static void Show(string op, string scenario, string sound, string context = "")
    {
        var text = Text.For(op);
        var xml = new XmlDocument();
        xml.LoadXml("<toast><visual><binding template=\"ToastGeneric\"><text/><text/></binding></visual>"
                  + "<actions><action arguments=\"dismiss\" activationType=\"system\"/></actions></toast>");
        ((XmlElement)xml.SelectSingleNode("/toast")).SetAttribute(
            "scenario", Settings.Scenarios.Contains(scenario) ? scenario : "alarm");
        var lines = xml.GetElementsByTagName("text");
        lines[0].InnerText = text.Title;
        lines[1].InnerText = text.Body;
        if (context.Length > 0)
        {
            // Third line, e.g. "git commit · my-repo · key …1A2B3C4D", so
            // back-to-back requests can be told apart.
            var line = xml.CreateElement("text");
            line.SetAttribute("placement", "attribution");
            line.InnerText = Clean(context);
            lines[1].ParentNode.AppendChild(line);
        }
        ((XmlElement)xml.GetElementsByTagName("action")[0]).SetAttribute("content", text.Dismiss);

        var audio = xml.CreateElement("audio");
        if (sound == "silent")
        {
            audio.SetAttribute("silent", "true");
        }
        else
        {
            audio.SetAttribute("src", sound);
            if (sound.Contains(".Looping.", StringComparison.Ordinal))
            {
                audio.SetAttribute("loop", "true");
                // Looping audio requires a long-duration toast.
                ((XmlElement)xml.SelectSingleNode("/toast")).SetAttribute("duration", "long");
            }
        }
        xml.SelectSingleNode("/toast").AppendChild(audio);

        var toast = new ToastNotification(xml)
        {
            Tag = Tag,
            Group = Group,
            // Safety net only: the toast is always removed explicitly.
            ExpirationTime = DateTimeOffset.Now.AddMinutes(30),
        };
        ToastNotificationManager.CreateToastNotifier().Show(toast);
    }

    // The alias can be run by any local process: keep the line to one short row
    // of printable text, cut on whole characters.
    private static string Clean(string context)
    {
        // Control and format characters (including bidi overrides) are dropped.
        var printable = new string(context.Where(c =>
            !char.IsControl(c) &&
            char.GetUnicodeCategory(c) != System.Globalization.UnicodeCategory.Format).ToArray());
        var info = new System.Globalization.StringInfo(printable);
        return info.LengthInTextElements > 120 ? info.SubstringByTextElements(0, 120) : printable;
    }

    // Removal must never throw: it runs on every exit path.
    public static void Remove()
    {
        try { ToastNotificationManager.History.Remove(Tag, Group); }
        catch (Exception) { /* nothing left to clean; the expiry still applies */ }
    }

    public static void ShowUntilStdinCloses(string op, string scenario, string sound, string context)
    {
        Show(op, scenario, sound, context);
        try
        {
            using var stdin = Console.OpenStandardInput();
            stdin.CopyTo(Stream.Null);
        }
        catch (IOException)
        {
            // A broken pipe means the caller is gone: remove the toast anyway.
        }
        finally
        {
            Remove();
        }
    }
}
