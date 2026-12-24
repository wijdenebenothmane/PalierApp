using Palier.Domain.Entities;

namespace Palier.Application.Parsing;

public sealed record ExerciseMatch(Exercise Exercise, double Score);

/// <summary>Finds the exercise behind the words someone used, tolerating typos, plurals, word order and spacing.</summary>
public sealed class ExerciseMatcher
{
    /// <summary>At or above: safe to use without asking.</summary>
    public const double Confident = 0.8;
    private const double Similar = 0.5;

    private sealed record Label(Exercise Exercise, string Compact, string[] Tokens, bool Personal);

    private readonly List<Label> _labels = [];

    /// <param name="exercises">Catalogue and custom exercises visible to the user.</param>
    /// <param name="personalAliases">The user's own words, which win over everything else.</param>
    public ExerciseMatcher(IEnumerable<Exercise> exercises, IReadOnlyDictionary<Guid, string[]>? personalAliases = null)
    {
        foreach (var exercise in exercises)
        {
            var personal = personalAliases?.GetValueOrDefault(exercise.Id) ?? [];
            foreach (var alias in personal) Add(exercise, alias, true);
            foreach (var alias in exercise.Aliases.Append(exercise.NameEn).Append(exercise.NameFr))
                Add(exercise, alias, exercise.OwnerId is not null);
        }
    }

    private void Add(Exercise exercise, string label, bool personal)
    {
        var tokens = TextNormalizer.NameTokens(label);
        if (tokens.Length > 0) _labels.Add(new(exercise, string.Concat(tokens), tokens, personal));
    }

    public ExerciseMatch? Best(string name)
    {
        var best = Search(name, 1).FirstOrDefault();
        return best?.Score >= Confident ? best : null;
    }

    public IReadOnlyList<ExerciseMatch> Search(string name, int take = 5)
    {
        var tokens = TextNormalizer.NameTokens(name);
        if (tokens.Length == 0) return [];
        var compact = string.Concat(tokens);

        return [.. _labels
            .Select(l => (l.Exercise, Score: Score(tokens, compact, l) + (l.Personal ? 0.02 : 0)))
            .Where(x => x.Score >= Similar)
            .GroupBy(x => x.Exercise.Id)
            .Select(g => g.MaxBy(x => x.Score))
            .OrderByDescending(x => x.Score)
            .Take(take)
            .Select(x => new ExerciseMatch(x.Exercise, Math.Min(1, Math.Round(x.Score, 3))))];
    }

    private static double Score(string[] tokens, string compact, Label label)
    {
        if (compact == label.Compact) return 1;

        var matched = 0.0;
        var remaining = label.Tokens.ToList();
        foreach (var token in tokens)
        {
            var (best, ratio) = (-1, 0.0);
            for (var i = 0; i < remaining.Count; i++)
            {
                var r = Ratio(token, remaining[i]);
                if (r > ratio) (best, ratio) = (i, r);
            }
            if (ratio < 0.75) continue;
            matched += ratio;
            remaining.RemoveAt(best);
        }

        var words = 2 * matched / (tokens.Length + label.Tokens.Length);
        return Math.Max(words, Ratio(compact, label.Compact)) * 0.98;
    }

    /// <summary>1 for identical strings, down to 0. Counts a swap of two neighbours as one mistake.</summary>
    private static double Ratio(string a, string b)
    {
        if (a == b) return 1;
        var longest = Math.Max(a.Length, b.Length);
        if (longest == 0 || Math.Abs(a.Length - b.Length) > longest / 2) return 0;

        var d = new int[a.Length + 1, b.Length + 1];
        for (var i = 0; i <= a.Length; i++) d[i, 0] = i;
        for (var j = 0; j <= b.Length; j++) d[0, j] = j;
        for (var i = 1; i <= a.Length; i++)
            for (var j = 1; j <= b.Length; j++)
            {
                var cost = a[i - 1] == b[j - 1] ? 0 : 1;
                d[i, j] = Math.Min(Math.Min(d[i - 1, j] + 1, d[i, j - 1] + 1), d[i - 1, j - 1] + cost);
                if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1])
                    d[i, j] = Math.Min(d[i, j], d[i - 2, j - 2] + 1);
            }
        return 1 - (double)d[a.Length, b.Length] / longest;
    }
}
