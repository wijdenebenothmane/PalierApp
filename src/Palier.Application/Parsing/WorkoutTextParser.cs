using System.Globalization;
using System.Text.RegularExpressions;

namespace Palier.Application.Parsing;

/// <summary>A run of sets at one weight. Null or empty means the text did not say.</summary>
public sealed record ParsedGroup(
    decimal? WeightKg, bool Bodyweight, IReadOnlyList<int> Reps, int? Sets, decimal? Rpe, bool IsWarmup);

public sealed record ParsedExercise(string Name, IReadOnlyList<ParsedGroup> Groups);

/// <summary>
/// Reads a workout the way people say it, in English, French or a Tunisian mix, with or without line breaks:
/// "Lat pull down 60kg 10rep b 3 seriesLong pull b 40kg 3 series 1 repFace pull b 10kg".
/// It only reports what the text says; filling gaps from history is WorkoutService's job.
/// </summary>
public static partial class WorkoutTextParser
{
    private const decimal LbToKg = 0.45359237m;

    public static IReadOnlyList<ParsedExercise> Parse(string? text)
    {
        if (string.IsNullOrWhiteSpace(text)) return [];

        var exercises = new List<ParsedExercise>();
        var draft = new Draft();
        var newLine = false;

        foreach (var token in MergeNumbers(Tokenize(Prepare(text))))
        {
            switch (token.Kind)
            {
                case Kind.NewLine:
                    newLine = true;
                    continue;

                case Kind.Word:
                    var filler = TextNormalizer.Fillers.Contains(token.Text);
                    if (filler && (draft.HasQuantity || draft.Words.Count == 0)) continue;
                    // A name after quantities, or a second name on its own line, starts the next exercise.
                    if (draft.Words.Count > 0 && (draft.HasQuantity || newLine))
                    {
                        draft.FlushTo(exercises);
                        draft = new Draft();
                        if (filler) continue;
                    }
                    draft.Words.Add(token.Text);
                    break;

                default:
                    draft.Apply(token);
                    break;
            }
            newLine = false;
        }

        draft.FlushTo(exercises);
        return exercises;
    }

    // ── Preparation ──────────────────────────────────────────────────────

    private static string Prepare(string text)
    {
        // Pasted or dictated text often loses its line breaks: "3 seriesLong pull", "10kgFace pull".
        var t = GluedRegex().Replace(text.Replace("\r\n", "\n"), "\n");
        t = TextNormalizer.Fold(t).Replace('×', 'x').Replace('*', 'x');
        t = SingleArmRegex().Replace(t, "single arm");
        t = NumberWords.Replace(t);
        t = PerSideRegex().Replace(t, " ");
        return DecimalCommaRegex().Replace(t, "$1.$2");
    }

    // ── Tokens ───────────────────────────────────────────────────────────

    private enum Kind { Word, NewLine, Weight, Bodyweight, Reps, Sets, SetsByReps, Times, Rpe, Warmup, Number }

    private sealed record Token(Kind Kind, string Text = "", IReadOnlyList<decimal>? Values = null, bool HasUnit = false)
    {
        public decimal First => Values![0];
    }

    private static IEnumerable<Token> Tokenize(string text)
    {
        foreach (Match m in TokenRegex().Matches(text))
        {
            if (m.Groups["nl"].Success) yield return new(Kind.NewLine);
            else if (m.Groups["rpe"].Success) yield return new(Kind.Rpe, Values: [Num(m.Groups["rpe"])]);
            else if (m.Groups["rir"].Success) yield return new(Kind.Rpe, Values: [10 - Num(m.Groups["rir"])]);
            else if (m.Groups["body"].Success) yield return new(Kind.Bodyweight);
            else if (m.Groups["warm"].Success) yield return new(Kind.Warmup);
            else if (m.Groups["w"].Success) yield return new(Kind.Weight, Values: [ToKg(Num(m.Groups["w"]), m.Groups["wu"].Value)]);
            else if (m.Groups["sa"].Success)
            {
                List<decimal> values = [Num(m.Groups["sa"]), Num(m.Groups["sb"])];
                if (m.Groups["sc"].Success) values.Add(ToKg(Num(m.Groups["sc"]), m.Groups["scu"].Value));
                yield return new(Kind.SetsByReps, Values: values, HasUnit: m.Groups["su"].Success);
            }
            else if (m.Groups["list"].Success)
            {
                var reps = DigitsRegex().Matches(m.Groups["list"].Value).Select(d => decimal.Parse(d.Value, CultureInfo.InvariantCulture)).ToList();
                // "8-12 reps" is a range, not two sets: keep the number that was certainly done.
                var range = reps.Count == 2 && m.Groups["list"].Value.Contains('-') && reps[0] < reps[1];
                yield return new(Kind.Reps, Values: range ? [reps[0]] : reps);
            }
            else if (m.Groups["reps"].Success) yield return new(Kind.Reps, Values: [Num(m.Groups["reps"])]);
            else if (m.Groups["sets"].Success) yield return new(Kind.Sets, Values: [Num(m.Groups["sets"])]);
            else if (m.Groups["times"].Success) yield return new(Kind.Times, Values: [Num(m.Groups["times"])]);
            else if (m.Groups["num"].Success) yield return new(Kind.Number, Values: [Num(m.Groups["num"])]);
            else if (m.Groups["word"].Success) yield return new(Kind.Word, m.Groups["word"].Value);
        }
    }

    /// <summary>"60 10 10 8" arrives as four bare numbers but only makes sense as a whole.</summary>
    private static IEnumerable<Token> MergeNumbers(IEnumerable<Token> tokens)
    {
        List<decimal> run = [];
        foreach (var token in tokens)
        {
            if (token.Kind == Kind.Number)
            {
                run.Add(token.First);
                continue;
            }
            if (run.Count > 0)
            {
                yield return new(Kind.Number, Values: run);
                run = [];
            }
            yield return token;
        }
        if (run.Count > 0) yield return new(Kind.Number, Values: run);
    }

    private static decimal Num(Group g) => decimal.Parse(g.Value, CultureInfo.InvariantCulture);

    private static decimal ToKg(decimal value, string unit) =>
        unit.StartsWith("lb") || unit.StartsWith("pound") || unit.StartsWith("livre")
            ? Math.Round(value * LbToKg * 2, MidpointRounding.AwayFromZero) / 2
            : value;

    // ── Building one exercise ────────────────────────────────────────────

    private sealed class DraftGroup
    {
        public decimal? Weight;
        public bool Bodyweight;
        public List<int> Reps = [];
        public int? Sets;
        public decimal? Rpe;
        public bool Warmup;

        public bool HasLoad => Weight is not null || Bodyweight;
        public bool HasQuantity => HasLoad || Reps.Count > 0 || Sets is not null;
    }

    private sealed class Draft
    {
        public List<string> Words { get; } = [];
        private readonly List<DraftGroup> _groups = [new()];

        private DraftGroup Current => _groups[^1];
        public bool HasQuantity => _groups.Any(g => g.HasQuantity);

        public void Apply(Token token)
        {
            switch (token.Kind)
            {
                case Kind.Weight: SetWeight(token.First); break;
                case Kind.Bodyweight:
                    if (Current.HasLoad) Next();
                    Current.Bodyweight = true;
                    break;
                case Kind.Reps: SetReps(token.Values!); break;
                case Kind.Sets: SetSets(token.First); break;
                case Kind.Rpe: Current.Rpe = Math.Clamp(token.First, 1, 10); break;
                case Kind.Warmup: Current.Warmup = true; break;
                case Kind.Times:
                    if (Current.Reps.Count == 0) SetReps(token.Values!);
                    else if (Current.Sets is null) SetSets(token.First);
                    else SetReps(token.Values!);
                    break;
                case Kind.SetsByReps: SetsByReps(token.Values!, token.HasUnit); break;
                case Kind.Number: Numbers(token.Values!); break;
            }
        }

        private void Next() => _groups.Add(new());

        private void SetWeight(decimal kg)
        {
            if (Current.HasLoad) Next();
            Current.Weight = kg;
        }

        private void SetReps(IReadOnlyList<decimal> reps)
        {
            if (Current.Reps.Count > 0) Next();
            Current.Reps = [.. reps.Select(r => (int)r).Where(r => r > 0)];
        }

        private void SetSets(decimal sets)
        {
            if (Current.Sets is not null) Next();
            Current.Sets = Math.Clamp((int)sets, 1, 20);
        }

        private void SetsByReps(IReadOnlyList<decimal> v, bool explicitSets)
        {
            // "60 x 10 (x 3)" is weight first; "3 x 10 (x 60)" is sets first.
            if (!explicitSets && v[0] > 12)
            {
                SetWeight(v[0]);
                SetReps([v[1]]);
                if (v.Count > 2) SetSets(v[2]);
                return;
            }
            if (Current.Sets is not null || Current.Reps.Count > 0) Next();
            Current.Sets = Math.Clamp((int)v[0], 1, 20);
            Current.Reps = [(int)v[1]];
            if (v.Count > 2) SetWeight(v[2]);
        }

        private void Numbers(IReadOnlyList<decimal> v)
        {
            var i = 0;
            var afterSets = Current.Sets is not null && Current.Reps.Count == 0 && v[0] <= 30 && v[0] % 1 == 0;
            if (!afterSets && !Current.HasLoad) SetWeight(v[i++]);

            var rest = v.Skip(i).ToList();
            if (rest.Count == 0) return;
            // "60 10 3": weight, reps, sets. "60 10 10 8": weight, then one number per set.
            if (rest.Count == 2 && Current.Sets is null && Current.Reps.Count == 0 && rest[1] <= 6 && rest[1] < rest[0])
            {
                SetReps([rest[0]]);
                SetSets(rest[1]);
            }
            else if (rest.Count == 1 && Current.Reps.Count > 0 && Current.Sets is null && rest[0] <= 10)
                SetSets(rest[0]);
            else
                SetReps(rest);
        }

        public void FlushTo(List<ParsedExercise> output)
        {
            var words = Words.ToList();
            while (words.Count > 0 && TextNormalizer.Fillers.Contains(words[0])) words.RemoveAt(0);
            while (words.Count > 0 && TextNormalizer.Fillers.Contains(words[^1])) words.RemoveAt(words.Count - 1);
            if (words.Count == 0) return;

            var groups = new List<ParsedGroup>();
            foreach (var g in _groups.Where(g => g.HasQuantity))
            {
                var previous = groups.LastOrDefault();
                groups.Add(new ParsedGroup(
                    g.HasLoad ? g.Weight : previous?.WeightKg,
                    g.HasLoad ? g.Bodyweight : previous?.Bodyweight ?? false,
                    g.Reps, g.Sets, g.Rpe, g.Warmup));
            }

            var name = string.Join(' ', words);
            output.Add(new ParsedExercise(char.ToUpperInvariant(name[0]) + name[1..], groups));
        }
    }

    // ── Patterns ─────────────────────────────────────────────────────────

    [GeneratedRegex(@"(?<=[\p{Ll}0-9])(?=\p{Lu}\p{Ll})")]
    private static partial Regex GluedRegex();

    [GeneratedRegex(@"\b(?:one|1)[ -]arm(?:ed)?\b|\b(?:a )?un (?:seul )?bras\b|\ba une main\b")]
    private static partial Regex SingleArmRegex();

    [GeneratedRegex(@"\b(?:each|per|par|chaque|kol)\s+(?:side|hand|arm|leg|dumbbell|bras|main|cote|jambe|haltere)s?\b")]
    private static partial Regex PerSideRegex();

    [GeneratedRegex(@"(\d),(\d{1,2})(?=\s*(?:kgs?|kilos?|k|lbs?)\b|\s*x\s*\d)")]
    private static partial Regex DecimalCommaRegex();

    [GeneratedRegex(@"\d+")]
    private static partial Regex DigitsRegex();

    private const string Unit = @"(?:kgs?|kilogrammes?|kilograms?|kilos?|k|lbs?|pounds?|livres?)\b";
    private const string RepWord = @"(?:reps?|repetitions?|fois|times|coups|marrat|marra)\b";
    private const string SetWord = @"(?:sets?|series?)\b";

    [GeneratedRegex(
        @"(?<nl>\n)" +
        @"|rpe\s*(?<rpe>\d+(?:\.\d)?)" +
        @"|(?<rir>\d)\s*rir\b" +
        @"|(?<body>\b(?:poids d[ue] corps|body\s?weight|bw|pdc)\b)" +
        @"|(?<warm>\b(?:warm\s?-?up|echauffement|chauffe)\b)" +
        // 60kg, 2x20kg (a pair of dumbbells)
        @"|(?<![\d.])(?:2\s*x\s*)?(?<w>\d{1,3}(?:\.\d{1,2})?)\s*(?<wu>" + Unit + ")" +
        // 3x10, 3 sets of 10, 3x10x60kg, 60x10x3
        @"|(?<![\d.])(?<sa>\d{1,3}(?:\.\d{1,2})?)\s*(?<su>" + SetWord + @")?\s*(?:x|\bde\b|\bof\b)\s*(?<sb>\d{1,3})(?![\d.])(?!\s*" + Unit + @")(?:\s*" + RepWord + @")?" +
        @"(?:\s*x\s*(?<sc>\d{1,3}(?:\.\d{1,2})?)(?!\d)\s*(?<scu>" + Unit + ")?)?" +
        // 10,10,8 or 10/10/8 or 10-8-6 (reps)
        @"|(?<![\d.])(?<list>\d{1,3}(?:\s*[,/+\-]\s*\d{1,3})+)(?![\d.])(?!\s*(?:" + Unit + "|" + SetWord + @"|x))(?:\s*" + RepWord + ")?" +
        @"|(?<![\d.])(?<reps>\d{1,3})\s*" + RepWord +
        @"|\b(?:reps?|repetitions?)\s*[:=]?\s*(?<reps>\d{1,3})\b(?!\s*(?:" + Unit + "|" + SetWord + "))" +
        @"|(?<![\d.])(?<sets>\d{1,2})\s*" + SetWord +
        @"|\b" + SetWord + @"\s*[:=]?\s*(?<sets>\d{1,2})\b(?!\s*(?:" + Unit + "|" + RepWord + "))" +
        @"|\bx\s*(?<times>\d{1,3})(?![\d.])(?!\s*" + Unit + ")" +
        @"|(?<![\d.])(?<num>\d{1,3}(?:\.\d{1,2})?)(?![\d.])" +
        @"|(?<word>[a-z]+)")]
    private static partial Regex TokenRegex();
}
