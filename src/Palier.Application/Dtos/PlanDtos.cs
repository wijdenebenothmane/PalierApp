using Palier.Domain.Entities;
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

/// <param name="ExerciseIds">Exactly these, with weights proposed by the server. Used when <paramref name="Exercises"/> is empty; an empty list is a day of cardio alone.</param>
/// <param name="Cardio">Null keeps what the plan before had on that weekday.</param>
public sealed record PlanDayInput(DayOfWeek Weekday, PlanFocus Focus, IReadOnlyList<Muscle> Muscles, IReadOnlyList<PlanExerciseInput>? Exercises = null,
    IReadOnlyList<Guid>? ExerciseIds = null, IReadOnlyList<PlanCardioInput>? Cardio = null);

public sealed record PlanExerciseInput(Guid ExerciseId, IReadOnlyList<decimal> WeightsKg, int Reps, decimal StepKg);

/// <summary>The exercises of one weekday from now on. Weights are those of today.</summary>
/// <param name="Cardio">Null leaves the cardio of the day as it is.</param>
public sealed record SavePlanDayRequest(IReadOnlyList<PlanExerciseInput> Exercises, IReadOnlyList<PlanCardioInput>? Cardio = null);

/// <summary>The session of one date only. Weights are those to lift that day.</summary>
/// <param name="Cardio">Null leaves the cardio of that date as it is.</param>
/// <param name="Focus">What to call it. Null: worked out from what is in it.</param>
public sealed record SaveSessionRequest(IReadOnlyList<PlanExerciseInput> Exercises, IReadOnlyList<PlanCardioInput>? Cardio = null, PlanFocus? Focus = null);

/// <summary>What of the plan can change without making it again. Null stays as it is.</summary>
public sealed record UpdatePlanRequest(int? Weeks = null, int? StepWeeks = null, int? RestSeconds = null, int? RepPauseSeconds = null, decimal? BodyWeightKg = null);

public sealed record MovePlanDayRequest(DayOfWeek To);

public sealed record MoveSessionRequest(PlanFocus? Focus = null, DayOfWeek? PlanDay = null, bool Rest = false);

public sealed record CloseSessionRequest(IReadOnlyList<Guid>? Exercises = null, IReadOnlyList<string>? Machines = null, bool Reopen = false);

/// <summary>An exercise or a cardio machine of a session.</summary>
public sealed record PlanItemRef(Guid? ExerciseId, string? Machine = null);

public sealed record PlanSwap(PlanItemRef Out, PlanChange In);

public sealed record PlanCardioChange(string Machine, CardioEffort Effort);

/// <summary>What to do to a session, in this order. What is not named stays as it is.</summary>
/// <param name="Order">These first, in this order; the others follow as they were.</param>
public sealed record PlanEdit(
    IReadOnlyList<PlanSwap>? Swap = null, IReadOnlyList<PlanItemRef>? Remove = null, IReadOnlyList<PlanChange>? Put = null,
    IReadOnlyList<PlanCardioChange>? Cardio = null, IReadOnlyList<PlanItemRef>? Order = null);

/// <summary>What the session of a date is made from, before the changes.</summary>
public enum SessionStart { Current, Empty, Logged }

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
/// <param name="Own">Made for this date only.</param>
public sealed record PlanSessionDto(DateOnly Date, PlanFocus Focus, SessionStatus Status, DayOfWeek PlanDay, bool Own = false);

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
    IReadOnlyList<PlannedCardioDto> Cardio,
    /// <summary>Made for this date only: the fixed week has something else.</summary>
    bool Own = false);

// ── Moving sessions ────────────────────────────────────────────────────────

/// <summary>What a date asks for now, and what became of the sessions around it.</summary>
/// <param name="LeftOver">A session that found no other place this week, to be put on one of <paramref name="FreeDays"/> or skipped.</param>
/// <param name="Week">Every session of that week, as it stands.</param>
public sealed record PlanMoveDto(
    bool Changed, string Message, DateOnly Date, PlanFocus? LeftOver, DayOfWeek? LeftOverPlanDay, IReadOnlyList<DateOnly> FreeDays, IReadOnlyList<PlanSessionDto> Week);

/// <summary>The session of one date after a change.</summary>
/// <param name="LeftOver">The session it took the place of, when that one has no other day this week.</param>
/// <param name="StillLogged">Done that day but not in the session: a change of the plan never touches the journal.</param>
public sealed record PlanEditDto(
    string Message, PlanDateDto? Session, PlanFocus? LeftOver, DayOfWeek? LeftOverPlanDay, IReadOnlyList<DateOnly> FreeDays, IReadOnlyList<string> StillLogged);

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
