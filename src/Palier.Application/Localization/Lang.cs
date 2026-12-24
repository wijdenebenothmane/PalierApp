using System.Globalization;

namespace Palier.Application.Localization;

/// <summary>Request language: Accept-Language for the app, the account language for MCP calls.</summary>
public static class Lang
{
    public const string French = "fr";
    public const string English = "en";
    public static readonly string[] Supported = [English, French];

    public static bool IsSupported(string? language) => language is not null && Supported.Contains(language);

    public static bool IsFrench => CultureInfo.CurrentUICulture.TwoLetterISOLanguageName == French;
    public static string Current => IsFrench ? French : English;

    public static string T(string en, string fr) => IsFrench ? fr : en;

    public static void Use(string language) =>
        CultureInfo.CurrentUICulture = CultureInfo.GetCultureInfo(IsSupported(language) ? language : English);

    /// <summary>62.5 → "62.5" or "62,5"; 60.00 → "60".</summary>
    public static string Kg(decimal kg) =>
        kg.ToString("0.##", CultureInfo.InvariantCulture).Replace('.', IsFrench ? ',' : '.');
}
