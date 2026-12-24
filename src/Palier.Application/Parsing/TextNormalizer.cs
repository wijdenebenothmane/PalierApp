using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace Palier.Application.Parsing;

/// <summary>Shared text clean-up for the parser and the exercise matcher.</summary>
public static partial class TextNormalizer
{
    /// <summary>
    /// Words that link things together but carry no meaning: English, French, and Tunisian "b" / "bel" (with), "w" (and).
    /// </summary>
    public static readonly HashSet<string> Fillers =
    [
        "a", "an", "and", "at", "after", "did", "do", "done", "each", "for", "i", "in", "my", "of", "on", "per", "same",
        "that", "the", "then", "to", "today", "was", "weight", "with", "x",
        "ai", "aujourd", "apres", "au", "avec", "charge", "chaque", "d", "de", "des", "du", "en", "ensuite", "et",
        "fait", "hui", "j", "je", "l", "la", "le", "les", "meme", "par", "poids", "pour", "puis", "sur",
        "b", "bi", "bel", "bil", "el", "fi", "kol", "lyoum", "mbaad", "w", "wa"
    ];

    public static string Fold(string text)
    {
        var sb = new StringBuilder(text.Length);
        foreach (var c in text.Normalize(NormalizationForm.FormD))
            if (CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark)
                sb.Append(c is '’' or '‘' ? '\'' : char.ToLowerInvariant(c));
        return sb.ToString().Normalize(NormalizationForm.FormC);
    }

    /// <summary>Meaningful words of an exercise name: "Tirages à la poulie" → [tirage, cable].</summary>
    public static string[] NameTokens(string name) =>
        [.. WordRegex().Matches(Fold(name)).Select(m => m.Value).Where(w => !Fillers.Contains(w)).Select(Canonical)];

    private static string Canonical(string word) => word switch
    {
        "db" or "haltere" or "halteres" or "dumbbells" or "dumbell" or "dumbells" => "dumbbell",
        "bb" or "barre" => "barbell",
        "poulie" => "cable",
        "tricep" => "triceps",
        "bicep" => "biceps",
        "triceps" or "biceps" or "abs" or "press" => word,
        _ => word.Length > 4 && word[^1] == 's' && word[^2] != 's' ? word[..^1] : word
    };

    [GeneratedRegex("[a-z0-9]+")]
    private static partial Regex WordRegex();
}
