using Palier.Domain.Enums;

namespace Palier.Application.Dtos;

// ── Making a plan ──────────────────────────────────────────────────────────

/// <summary>The answers of the onboarding. Days without exercises are filled from <paramref name="ExerciseIds"/>.</summary>
/// <param name="ExerciseIds">What the gym has and the user wants to do, favourites first.</param>
public sealed record PlanRequest(
    PlanRoutine Routine, IReadOnlyList<PlanDayInput> Days,
    int Sets, int Reps, int RestSeconds, int RepPauseSeconds, bool Ramp,
    TrainingLevel Level, decimal BodyWeightKg, int StepWeeks, int Weeks, DateOnly? StartsOn = null,
    IReadOnlyList<Guid>? ExerciseIds = null);

public sealed record PlanDayInput(DayOfWeek Weekday, PlanFocus Focus, IReadOnlyList<Muscle> Muscles, IReadOnlyList<PlanExerciseInput>? Exercises = null);

public sealed record PlanExerciseInput(Guid ExerciseId, IReadOnlyList<decimal> WeightsKg, int Reps, decimal StepKg);

/// <summary>The exercises of one weekday from now on. Weights are those of today.</summary>
public sealed record SavePlanDayRequest(IReadOnlyList<PlanExerciseInput> Exercises);

// ── Reading it ─────────────────────────────────────────────────────────────

public sealed record PlanExerciseDto(
    Guid ExerciseId, string Name, Muscle Muscle, Equipment Equipment,
    /// <summary>The sets of the current period.</summary>
    IReadOnlyList<decimal> WeightsKg, int Reps, decimal StepKg,
    /// <summary>Where the plan leads if every period is earned.</summary>
    IReadOnlyList<decimal> FinalWeightsKg, int FinalReps,
    decimal Kcal);

public sealed record PlanWeekdayDto(
    DayOfWeek Weekday, PlanFocus Focus, IReadOnlyList<Muscle> Muscles, int Minutes, int Kcal, IReadOnlyList<PlanExerciseDto> Exercises);

/// <summary>A proposal, before anything is saved.</summary>
public sealed record PlanDraftDto(IReadOnlyList<PlanWeekdayDto> Days, int Sessions, DateOnly StartsOn, DateOnly EndsOn);

public enum SessionStatus { Upcoming, Today, Done, Partial, Missed }

public sealed record PlanSessionDto(DateOnly Date, PlanFocus Focus, SessionStatus Status);

public sealed record PlanDto(
    PlanRoutine Routine, DateOnly StartsOn, DateOnly EndsOn, int Weeks, int StepWeeks,
    int Sets, int Reps, int RestSeconds, int RepPauseSeconds, bool Ramp, TrainingLevel Level, decimal BodyWeightKg,
    DateOnly Today,
    /// <summary>From 1. 0 before the plan starts.</summary>
    int Week,
    int SessionsDone, int SessionsMissed, int KcalBurned,
    /// <summary>When the weights go up next, null in the last period.</summary>
    DateOnly? NextStepOn,
    IReadOnlyList<PlanWeekdayDto> Days,
    /// <summary>Every session from the first day to the last.</summary>
    IReadOnlyList<PlanSessionDto> Sessions);

public sealed record PlannedSetDto(decimal WeightKg, int Reps, bool Done);

public sealed record PlannedExerciseDto(
    Guid ExerciseId, string Name, Muscle Muscle, Equipment Equipment,
    /// <summary>False for something done that day which the plan did not ask for.</summary>
    bool Planned,
    IReadOnlyList<PlannedSetDto> Sets,
    /// <summary>The weight, or the reps, went up with this period.</summary>
    bool Raised, decimal StepKg,
    decimal KcalPerSet, int SecondsPerSet, string? Note);

/// <summary>One date: what the plan asks for and what was done. Focus is null on a rest day with a workout.</summary>
public sealed record PlanDateDto(
    DateOnly Date, PlanFocus? Focus, IReadOnlyList<Muscle> Muscles, int Week, SessionStatus Status, IReadOnlyList<PlannedExerciseDto> Exercises);

// ── Ticking it off ─────────────────────────────────────────────────────────

/// <summary>The sets of these exercises as they now stand. Exercises left out are not touched.</summary>
public sealed record TickRequest(IReadOnlyList<TickExercise> Exercises);

public sealed record TickExercise(Guid ExerciseId, IReadOnlyList<PlannedSetDto> Sets);
