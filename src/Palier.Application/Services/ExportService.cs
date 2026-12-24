using System.Globalization;
using System.Text;
using Palier.Application.Interfaces;

namespace Palier.Application.Services;

/// <summary>Everything a user logged, one line per set, for a spreadsheet.</summary>
public sealed class ExportService(IWorkoutRepository workouts)
{
    public async Task<string> CsvAsync(Guid userId, CancellationToken ct)
    {
        var sb = new StringBuilder("date,exercise,set,weight_kg,reps,rpe,warmup,assumed,note\n");
        foreach (var w in (await workouts.ListAsync(userId, new(2000, 1, 1), DateOnly.MaxValue, ct)).OrderBy(w => w.Date))
            foreach (var e in w.Exercises.OrderBy(e => e.Position))
                foreach (var s in e.Sets.OrderBy(s => s.Position))
                    sb.Append(CultureInfo.InvariantCulture,
                        $"{w.Date:yyyy-MM-dd},{Escape(e.Exercise!.NameEn)},{s.Position + 1},{s.WeightKg:0.##},{s.Reps},{s.Rpe:0.#},{(s.IsWarmup ? 1 : 0)},{(s.IsAssumed ? 1 : 0)},{Escape(e.Note)}\n");
        return sb.ToString();
    }

    private static string Escape(string? value)
    {
        if (string.IsNullOrEmpty(value)) return "";
        // A leading = + - @ would run as a formula when the file is opened in a spreadsheet.
        if (value[0] is '=' or '+' or '-' or '@') value = "'" + value;
        return value.IndexOfAny([',', '"', '\n', '\r']) >= 0 ? $"\"{value.Replace("\"", "\"\"")}\"" : value;
    }
}
