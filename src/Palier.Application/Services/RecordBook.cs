using Palier.Application.Dtos;
using Palier.Application.Progression;
using Palier.Domain.Entities;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

/// <summary>Finds personal records by replaying the history. The first session is a baseline, not a record.</summary>
public static class RecordBook
{
    public static List<RecordDto> For(Exercise exercise, IReadOnlyList<SessionPoint> sessions)
    {
        var records = new List<RecordDto>();
        for (var i = 1; i < sessions.Count; i++)
            if (Best(exercise, sessions.Take(i), sessions[i]) is { } record)
                records.Add(record);
        return records;
    }

    /// <summary>Only the records nobody has beaten since, latest first: one per weight for reps, one for the heaviest, one for the estimated max.</summary>
    public static IEnumerable<RecordDto> Standing(Exercise exercise, IReadOnlyList<SessionPoint> sessions) =>
        For(exercise, sessions).OrderByDescending(r => r.Date).DistinctBy(r => (r.Kind, r.Kind == RecordKind.Reps ? r.WeightKg : 0));

    /// <summary>The most meaningful record of a session: heavier weight, then more reps at a weight, then estimated max.</summary>
    public static RecordDto? Best(Exercise exercise, IEnumerable<SessionPoint> before, SessionPoint session)
    {
        var past = before.SelectMany(s => s.Sets).Where(s => !s.IsAssumed).ToList();
        var sets = session.Sets.Where(s => !s.IsAssumed).ToList();
        if (past.Count == 0 || sets.Count == 0) return null;

        var top = sets.OrderByDescending(s => s.WeightKg).ThenByDescending(s => s.Reps).First();
        if (top.WeightKg > past.Max(s => s.WeightKg))
            return Record(RecordKind.Weight, top, T($"Heaviest ever: {Kg(top.WeightKg)} kg", $"Plus lourd que jamais : {Kg(top.WeightKg)} kg"));

        var atLeastAsHeavy = past.Where(s => s.WeightKg >= top.WeightKg).ToList();
        if (atLeastAsHeavy.Count > 0 && top.Reps > atLeastAsHeavy.Max(s => s.Reps))
            return Record(RecordKind.Reps, top, top.WeightKg == 0
                ? T($"Most reps ever: {top.Reps}", $"Record de reps : {top.Reps}")
                : T($"Most reps at {Kg(top.WeightKg)} kg: {top.Reps}", $"Record de reps à {Kg(top.WeightKg)} kg : {top.Reps}"));

        var best = sets.MaxBy(s => OneRepMax.Estimate(s.WeightKg, s.Reps))!;
        var e1Rm = OneRepMax.Estimate(best.WeightKg, best.Reps);
        return e1Rm > past.Max(s => OneRepMax.Estimate(s.WeightKg, s.Reps))
            ? Record(RecordKind.Strength, best, T($"Best estimated max: {Kg(e1Rm)} kg", $"Meilleur max estimé : {Kg(e1Rm)} kg"))
            : null;

        RecordDto Record(RecordKind kind, SetPoint set, string text) =>
            new(kind, exercise.Id, exercise.Name(Current), session.Date, set.WeightKg, set.Reps,
                OneRepMax.Estimate(set.WeightKg, set.Reps), text);
    }
}
