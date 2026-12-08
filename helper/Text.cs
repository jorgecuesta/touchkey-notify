using Windows.System.UserProfile;

namespace TouchkeyNotify;

public sealed record Text(string Title, string Body, string Dismiss)
{
    private static bool Spanish =>
        GlobalizationPreferences.Languages.FirstOrDefault()?.StartsWith("es", StringComparison.OrdinalIgnoreCase) == true;

    public static Text For(string op) => (Spanish, op) switch
    {
        (true, "decrypt") => new("Tocá tu llave", "gpg está esperando para descifrar", "Cerrar"),
        (true, _) => new("Tocá tu llave", "gpg está esperando tu firma", "Cerrar"),
        (false, "decrypt") => new("Touch your security key", "gpg is waiting to decrypt", "Dismiss"),
        (false, _) => new("Touch your security key", "gpg is waiting for your signature", "Dismiss"),
    };
}
