using System.Globalization;
using System.Text.RegularExpressions;

namespace Palier.Application.Parsing;

/// <summary>Turns spoken numbers into digits: "sixty two point five" → "62.5", "quatre-vingt-dix" → "90".</summary>
internal static partial class NumberWords
{
    private static readonly Dictionary<string, int> Values = new()
    {
        ["zero"] = 0, ["one"] = 1, ["two"] = 2, ["three"] = 3, ["four"] = 4, ["five"] = 5, ["six"] = 6, ["seven"] = 7,
        ["eight"] = 8, ["nine"] = 9, ["ten"] = 10, ["eleven"] = 11, ["twelve"] = 12, ["thirteen"] = 13, ["fourteen"] = 14,
        ["fifteen"] = 15, ["sixteen"] = 16, ["seventeen"] = 17, ["eighteen"] = 18, ["nineteen"] = 19, ["twenty"] = 20,
        ["thirty"] = 30, ["forty"] = 40, ["fifty"] = 50, ["sixty"] = 60, ["seventy"] = 70, ["eighty"] = 80, ["ninety"] = 90,
        ["un"] = 1, ["une"] = 1, ["deux"] = 2, ["trois"] = 3, ["quatre"] = 4, ["cinq"] = 5, ["sept"] = 7, ["huit"] = 8,
        ["neuf"] = 9, ["dix"] = 10, ["onze"] = 11, ["douze"] = 12, ["treize"] = 13, ["quatorze"] = 14, ["quinze"] = 15,
        ["seize"] = 16, ["vingt"] = 20, ["vingts"] = 20, ["trente"] = 30, ["quarante"] = 40, ["cinquante"] = 50,
        ["soixante"] = 60
    };

    public static string Replace(string folded) => RunRegex().Replace(folded, m => Convert(m.Value));

    private static string Convert(string run)
    {
        var output = new List<string>();
        int? current = null;
        var decimals = false;

        void Flush()
        {
            if (current is not { } value) return;
            if (decimals && output.Count > 0) output[^1] = $"{output[^1]}.{value}";
            else output.Add(value.ToString(CultureInfo.InvariantCulture));
            current = null;
            decimals = false;
        }

        foreach (var word in SplitRegex().Split(run).Where(w => w.Length > 0))
        {
            switch (word)
            {
                case "and" or "et": continue;
                case "point" or "virgule":
                    Flush();
                    decimals = true;
                    continue;
                case "hundred" or "cent" or "cents":
                    current = (current ?? 1) * 100;
                    continue;
            }

            var v = Values[word];
            if (current is not { } c) current = v;
            else if (v == 20 && c % 100 == 4) current = c - 4 + 80;                      // quatre-vingt
            else if (c % 100 == 0 && c > 0) current = c + v;                             // cent vingt
            else if (c % 100 is 60 or 80 && v < 20 && IsFrench(run)) current = c + v;    // soixante-dix, quatre-vingt-quinze
            else if (c % 10 == 0 && c % 100 >= 20 && v < 10) current = c + v;            // sixty two
            else if (c % 100 is 70 or 90 && v is 7 or 8 or 9 && IsFrench(run)) current = c + v; // soixante-dix-sept
            else { Flush(); current = v; }
        }
        Flush();
        return string.Join(' ', output);
    }

    private static bool IsFrench(string run) => run.Contains("soixante") || run.Contains("quatre");

    private const string Word =
        "zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|" +
        "eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|" +
        "un|une|deux|trois|quatre|cinq|sept|huit|neuf|dix|onze|douze|treize|quatorze|quinze|seize|vingts?|trente|" +
        "quarante|cinquante|soixante|cents?";

    [GeneratedRegex(@"\b(?:" + Word + @")(?:[ \-]+(?:(?:and|et|point|virgule)[ \-]+)?(?:" + Word + @"))*\b")]
    private static partial Regex RunRegex();

    [GeneratedRegex(@"[ \-]+")]
    private static partial Regex SplitRegex();
}
