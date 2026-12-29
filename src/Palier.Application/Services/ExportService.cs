using System.Globalization;
using System.Text;
using Palier.Application.Catalog;
using Palier.Application.Interfaces;

namespace Palier.Application.Services;

/// <summary>Everything a user logged, one line per set and one per go on a cardio machine, for a spreadsheet.</summary>
public sealed class ExportService(IWorkoutRepository workouts, ICardioRepository cardio)
{
    public async Task<string> CsvAsync(Guid userId, CancellationToken ct)
    {
        var sb = new StringBuilder("date,exercise,set,weight_kg,reps,rpe,warmup,assumed,note,minutes,speed_kmh,incline_percent,level,cadence,watts,distance_km,floors,heart_rate,kcal\n");
        foreach (var w in (await workouts.ListAsync(userId, new(2000, 1, 1), DateOnly.MaxValue, ct)).OrderBy(w => w.Date))
            foreach (var e in w.Exercises.OrderBy(e => e.Position))
                foreach (var s in e.Sets.OrderBy(s => s.Position))
                    sb.Append(CultureInfo.InvariantCulture,
                        $"{w.Date:yyyy-MM-dd},{Escape(e.Exercise!.NameEn)},{s.Position + 1},{s.WeightKg:0.##},{s.Reps},{s.Rpe:0.#},{(s.IsWarmup ? 1 : 0)},{(s.IsAssumed ? 1 : 0)},{Escape(e.Note)},,,,,,,,,,\n");
        foreach (var c in (await cardio.ListAsync(userId, ct)).OrderBy(c => c.Date).ThenBy(c => c.CreatedAt))
            sb.Append(CultureInfo.InvariantCulture,
                $"{c.Date:yyyy-MM-dd},{Escape(CardioCatalog.Find(c.Machine)?.NameEn ?? c.Machine)},,,,,,,{Escape(c.Note)},{c.Effort.Minutes:0.##},{c.Effort.SpeedKmh:0.##},{c.Effort.InclinePercent:0.##},{c.Effort.Level:0.##},{c.Effort.Cadence:0.##},{c.Effort.Watts:0.##},{c.Effort.DistanceKm:0.##},{c.Effort.Floors:0.##},{c.Effort.HeartRate:0.##},{c.Effort.Kcal:0.##}\n");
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
