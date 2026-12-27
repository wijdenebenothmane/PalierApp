using System.IO.Compression;
using System.Text.Json;
using Palier.Application.Parsing;

namespace Palier.Application.Catalog;

/// <param name="Media">Name of its animation in the dataset.</param>
public sealed record LibraryExercise(string Id, string Name, string Equipment, string Target, string[] Helpers, string Media, string[] En, string[] Fr)
{
    /// <summary>The page that shows the animation. It belongs to Gym visual, so Palier links to it and never copies it.</summary>
    public string AnimationUrl => $"https://github.com/hasaneyldrm/exercises-dataset/blob/main/videos/{Media}.gif";
}

/// <summary>
/// 1,324 exercises with instructions, from an open dataset (see exercise-library.LICENSE.txt). An admin looks here for the one
/// to add; nobody sees these in the app before that.
/// </summary>
public static class ExerciseLibrary
{
    private sealed record Entry(LibraryExercise Exercise, string[] Name, string[] Around);

    private static readonly Lazy<Dictionary<string, Entry>> Entries = new(Load);

    public static LibraryExercise? Find(string id) => Entries.Value.GetValueOrDefault(id.Trim())?.Exercise;

    /// <summary>English words, in any order. The best matches first; ones that share too little are left out.</summary>
    public static IReadOnlyList<LibraryExercise> Search(string words, int take = 8)
    {
        var asked = Words(words);
        if (asked.Length == 0) return [];
        return [.. Entries.Value.Values
            .Select(e => (e.Exercise, Score: Score(asked, e)))
            .Where(x => x.Score >= 0.5)
            .OrderByDescending(x => x.Score).ThenBy(x => x.Exercise.Id, StringComparer.Ordinal)
            .Take(take).Select(x => x.Exercise)];
    }

    /// <summary>Mostly how many of the words are there, then how little else the name says.</summary>
    private static double Score(string[] asked, Entry e)
    {
        var inName = asked.Count(w => e.Name.Contains(w));
        if (inName == 0) return 0;
        var around = asked.Count(w => !e.Name.Contains(w) && e.Around.Contains(w));
        return 0.8 * (inName + 0.6 * around) / asked.Length + 0.2 * inName / e.Name.Length;
    }

    private static string[] Words(string text) =>
        [.. new string([.. TextNormalizer.Fold(text).Select(c => char.IsAsciiLetterOrDigit(c) ? c : ' ')])
            .Split(' ', StringSplitOptions.RemoveEmptyEntries)
            .Select(w => w.Length > 3 && w.EndsWith('s') && !w.EndsWith("ss") ? w[..^1] : w)
            // What the dataset calls "lever" is a machine to everybody else.
            .Select(w => w is "lever" or "leverage" ? "machine" : w).Distinct()];

    private static Dictionary<string, Entry> Load()
    {
        using var packed = typeof(ExerciseLibrary).Assembly.GetManifestResourceStream("exercise-library.json.gz")!;
        using var json = new GZipStream(packed, CompressionMode.Decompress);
        return JsonSerializer.Deserialize<LibraryExercise[]>(json, JsonSerializerOptions.Web)!
            .ToDictionary(x => x.Id, x => new Entry(x, Words(x.Name), Words($"{x.Equipment} {x.Target} {string.Join(' ', x.Helpers)}")));
    }
}
