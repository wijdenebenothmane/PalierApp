namespace Palier.Application.Progression;

/// <summary>Epley estimate: comparable strength number for sets with different weights and reps.</summary>
public static class OneRepMax
{
    public static decimal Estimate(decimal weightKg, int reps) => reps switch
    {
        <= 0 => 0,
        1 => weightKg,
        // Past ~15 reps the formula drifts, so extra reps stop counting.
        _ => Math.Round(weightKg * (1 + Math.Min(reps, 15) / 30m), 1)
    };

    /// <summary>Reps to expect at a weight, given an estimated max.</summary>
    public static int RepsAt(decimal weightKg, decimal e1Rm) =>
        weightKg <= 0 ? 0 : Math.Max(1, (int)Math.Floor(30 * (e1Rm / weightKg - 1)));
}
