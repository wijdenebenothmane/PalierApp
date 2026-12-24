using Palier.Domain.Enums;

namespace Palier.Application.Progression;

public sealed record SetPoint(decimal WeightKg, int Reps, bool IsAssumed = false);

/// <summary>One exercise on one day: working sets only, warm-ups removed.</summary>
public sealed record SessionPoint(DateOnly Date, IReadOnlyList<SetPoint> Sets)
{
    /// <summary>The heaviest weight of the day is the one progress is judged on.</summary>
    public decimal TopWeightKg => Sets.Max(s => s.WeightKg);
    public IEnumerable<SetPoint> TopSets => Sets.Where(s => s.WeightKg == TopWeightKg);
    public decimal VolumeKg => Sets.Sum(s => s.WeightKg * s.Reps);
    public decimal BestE1Rm => Sets.Max(s => OneRepMax.Estimate(s.WeightKg, s.Reps));
}

public sealed record ProgressionRules(int RepMin, int RepMax, decimal StepKg, int ReviewDays, Equipment Equipment);

public enum ProgressionStatus
{
    /// <summary>Still earning reps at this weight.</summary>
    Building,
    /// <summary>Top of the rep range on every set: go heavier now, no need to wait.</summary>
    Ready,
    /// <summary>The review period has passed at this weight: time to go heavier.</summary>
    Due,
    /// <summary>The review period has passed and reps are going nowhere: change the plan.</summary>
    Stalled,
    /// <summary>Not trained for a while: ease back in.</summary>
    Comeback
}

public enum ProgressionAction { AddWeight, AddReps, Deload, Resume }

public sealed record ProgressionResult(
    ProgressionStatus Status,
    ProgressionAction Action,
    decimal CurrentWeightKg,
    IReadOnlyList<int> CurrentReps,
    decimal NextWeightKg,
    int TargetRepsMin,
    int TargetRepsMax,
    /// <summary>What the estimated max says the first set should give at the next weight.</summary>
    int ExpectedReps,
    int Sets,
    /// <summary>First day at the current weight.</summary>
    DateOnly Since,
    int DaysAtWeight,
    int SessionsAtWeight,
    /// <summary>The day the reminder is for.</summary>
    DateOnly DueOn,
    DateOnly LastDate,
    int DaysSinceLast,
    /// <summary>The step is a big share of the load: one set at the new weight, the rest at the old one.</summary>
    bool BigJump,
    decimal E1RmKg);
