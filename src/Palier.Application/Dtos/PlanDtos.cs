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
/// <param name="Cardio">Null leaves the cardio of the day as it is.</param>
public sealed record SavePlanDayRequest(IReadOnlyList<PlanExerciseInput> Exercises, IReadOnlyList<PlanCardioInput>? Cardio = null);

/// <summary>One exercise to add to a weekday or change on it. Null keeps what it has, or proposes something for a new one.</summary>
public sealed record PlanChange(Guid ExerciseId, IReadOnlyList<decimal>? WeightsKg, int? Reps);

// ── Reading it ─────────────────────────────────────────────────────────────

public sealed record PlanExerciseDto(
    Guid ExerciseId, string Name, Muscle Muscle, Equipment Equipment,
    /// <summary>The sets of the current period.</summary>
    IReadOnlyList<decimal> WeightsKg, int Reps, decimal StepKg,
    /// <summary>Where the plan leads if every period is earned.</summary>
    IReadOnlyList<decimal> FinalWeightsKg, int FinalReps,
    decimal Kcal);

public sealed record PlanWeekdayDto(
    DayOfWeek Weekday, PlanFocus Focus, IReadOnlyList<Muscle> Muscles, int Minutes, int Kcal, IReadOnlyList<PlanExerciseDto> Exercises,
    IReadOnlyList<PlanCardioDto> Cardio);

/// <summary>A proposal, before anything is saved.</summary>
public sealed record PlanDraftDto(IReadOnlyList<PlanWeekdayDto> Days, int Sessions, DateOnly StartsOn, DateOnly EndsOn);

public enum SessionStatus { Upcoming, Today, Done, Partial, Missed }

/// <param name="PlanDay">The day of the fixed week this session belongs to. Not that of the date when it was moved.</param>
public sealed record PlanSessionDto(DateOnly Date, PlanFocus Focus, SessionStatus Status, DayOfWeek PlanDay);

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
    decimal KcalPerSet, int SecondsPerSet, string? Note,
    /// <summary>The user closed the day without the sets that are not done.</summary>
    bool Skipped = false);

/// <summary>One date: what the plan asks for and what was done. Focus is null on a rest day with a workout.</summary>
public sealed record PlanDateDto(
    DateOnly Date, PlanFocus? Focus, IReadOnlyList<Muscle> Muscles, int Week, SessionStatus Status, IReadOnlyList<PlannedExerciseDto> Exercises,
    /// <summary>The day of the fixed week this session belongs to, null without one.</summary>
    DayOfWeek? PlanDay,
    IReadOnlyList<PlannedCardioDto> Cardio);

// ── Moving sessions ────────────────────────────────────────────────────────

/// <summary>What a date asks for now, and what became of the sessions around it.</summary>
/// <param name="LeftOver">A session that found no other place this week, to be put on one of <paramref name="FreeDays"/> or skipped.</param>
/// <param name="Week">Every session of that week, as it stands.</param>
public sealed record PlanMoveDto(
    bool Changed, string Message, DateOnly Date, PlanFocus? LeftOver, DayOfWeek? LeftOverPlanDay, IReadOnlyList<DateOnly> FreeDays, IReadOnlyList<PlanSessionDto> Week);

/// <summary>A day closed without everything it asked for, or opened again.</summary>
/// <param name="Skipped">What was left out, by name.</param>
/// <param name="StillOpen">What is neither done nor left out.</param>
public sealed record PlanCloseDto(string Message, DateOnly Date, SessionStatus Status, IReadOnlyList<string> Skipped, IReadOnlyList<string> StillOpen);

/// <summary>What was logged fits another session of the plan better than the one of that date.</summary>
public sealed record PlanMismatchDto(DateOnly Date, PlanFocus? Planned, PlanFocus LooksLike, DayOfWeek PlanDay);

// ── Ticking it off ─────────────────────────────────────────────────────────

/// <summary>The sets of these exercises as they now stand. Exercises left out are not touched.</summary>
public sealed record TickRequest(IReadOnlyList<TickExercise> Exercises);

public sealed record TickExercise(Guid ExerciseId, IReadOnlyList<PlannedSetDto> Sets);
