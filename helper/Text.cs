using Windows.System.UserProfile;

namespace TouchkeyNotify;

public sealed record Text(string Title, string Body, string Dismiss)
{
    private static bool Spanish =>
        GlobalizationPreferences.Languages.FirstOrDefault()?.StartsWith("es", StringComparison.OrdinalIgnoreCase) == true;

    public static Text For(string op) => (Spanish, op) switch
    {
        (true, "decrypt") => new("Tocá tu llave", "gpg está esperando para descifrar", "Cerrar"),
        (true, "fetch") => new("Tocá tu llave", "git está esperando para traer cambios", "Cerrar"),
        (true, "push") => new("Tocá tu llave", "git está esperando para subir cambios", "Cerrar"),
        (true, _) => new("Tocá tu llave", "gpg está esperando tu firma", "Cerrar"),
        (false, "decrypt") => new("Touch your security key", "gpg is waiting to decrypt", "Dismiss"),
        (false, "fetch") => new("Touch your security key", "git is waiting to fetch", "Dismiss"),
        (false, "push") => new("Touch your security key", "git is waiting to push", "Dismiss"),
        (false, _) => new("Touch your security key", "gpg is waiting for your signature", "Dismiss"),
    };
}
