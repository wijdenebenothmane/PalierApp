using Palier.Application.Progression;
using Palier.Domain.Enums;

namespace Palier.Application.Dtos;

// ── Exercises ──────────────────────────────────────────────────────────────

public sealed record ExerciseDto(
    Guid Id, string? Slug, string Name, string NameEn, string NameFr,
    Muscle Muscle, IReadOnlyList<Muscle> SecondaryMuscles, Equipment Equipment,
    int RepMin, int RepMax, decimal StepKg, int ReviewDays,
    /// <summary>The user's own words for it.</summary>
    IReadOnlyList<string> Aliases, string? Note, bool Muted, DateOnly? SnoozedUntil, bool Custom,
    int TimesDone, DateOnly? LastDate,
    /// <summary>Added by an admin, for everybody.</summary>
    bool Shared,
    /// <summary>Changes with its photo. Null without one.</summary>
    string? Picture,
    /// <summary>Metabolic equivalent: the apps work the calories out from it.</summary>
    decimal Met);

/// <param name="Name">In the language of the account.</param>
/// <param name="OtherName">The same in the other one of English and French.</param>
/// <param name="LibraryId">The same exercise in ExerciseLibrary: gives the instructions and the link to the animation.</param>
public sealed record CreateExerciseRequest(
    string Name, Muscle Muscle, Equipment Equipment, int? RepMin = null, int? RepMax = null, decimal? StepKg = null,
    IReadOnlyList<Muscle>? SecondaryMuscles = null, IReadOnlyList<string>? Aliases = null, string? Note = null,
    string? OtherName = null, string? LibraryId = null, IReadOnlyList<string>? HowToEn = null, IReadOnlyList<string>? HowToFr = null);

/// <summary>An exercise for the person who adds it, and nobody else.</summary>
public sealed record OwnExerciseRequest(string Name, Muscle Muscle, Equipment Equipment);

/// <param name="Exercise">The new one or, when nothing was added, the one the list already has.</param>
/// <param name="Similar">Others with a name close to it.</param>
public sealed record AddedExerciseDto(bool Added, ExerciseDto Exercise, string Message, IReadOnlyList<SimilarExercise> Similar);

/// <summary>Null fields are left unchanged.</summary>
public sealed record UpdateExerciseRequest(
    string? Name = null, Muscle? Muscle = null, Equipment? Equipment = null,
    int? RepMin = null, int? RepMax = null, decimal? StepKg = null, int? ReviewDays = null,
    IReadOnlyList<string>? Aliases = null, string? Note = null, bool? Muted = null, IReadOnlyList<Muscle>? SecondaryMuscles = null,
    string? OtherName = null, string? LibraryId = null, IReadOnlyList<string>? HowToEn = null, IReadOnlyList<string>? HowToFr = null)
{
    /// <summary>Touches the exercise itself, not only how this user trains it.</summary>
    public bool ChangesExercise => Name is not null || OtherName is not null || Muscle is not null || Equipment is not null ||
                                   SecondaryMuscles is not null || LibraryId is not null || HowToEn is not null || HowToFr is not null;
}

public sealed record SnoozeRequest(int Days);

public sealed record MergeExerciseRequest(Guid IntoId);

// ── Workouts ───────────────────────────────────────────────────────────────

public sealed record SetDto(decimal WeightKg, int Reps, decimal? Rpe = null, bool IsWarmup = false, bool IsAssumed = false);

public sealed record WorkoutExerciseDto(
    Guid ExerciseId, string Name, Muscle Muscle, Equipment Equipment, string? Note, IReadOnlyList<SetDto> Sets);

public sealed record WorkoutDto(
    Guid Id, DateOnly Date, string? Title, string? Notes, WorkoutSource Source,
    IReadOnlyList<WorkoutExerciseDto> Exercises, int SetCount, decimal VolumeKg);

/// <summary>Sets as said: anything null is filled from the last session and marked as assumed.</summary>
public sealed record LogSet(decimal? WeightKg = null, int? Reps = null, int? Count = null, decimal? Rpe = null, bool IsWarmup = false,
    /// <summary>The app sends back a number Palier assumed and nobody confirmed.</summary>
    bool IsAssumed = false);

public sealed record LogItem(string? Name, Guid? ExerciseId, IReadOnlyList<LogSet> Sets, string? Note = null);

public sealed record LogWorkoutRequest(
    DateOnly? Date = null, string? Text = null, IReadOnlyList<LogItem>? Items = null, string? Title = null, string? Notes = null);

/// <summary>Replaces a whole day, from the editor in the app.</summary>
public sealed record SaveWorkoutRequest(string? Title, string? Notes, IReadOnlyList<SaveWorkoutExercise> Exercises);

public sealed record SaveWorkoutExercise(Guid ExerciseId, string? Note, IReadOnlyList<SetDto> Sets);

public enum RecordKind { Weight, Reps, Strength }

public sealed record RecordDto(
    RecordKind Kind, Guid ExerciseId, string ExerciseName, DateOnly Date, decimal WeightKg, int Reps, decimal E1RmKg, string Text);

public sealed record SimilarExercise(Guid Id, string Name, double Score);

public sealed record LoggedExerciseDto(
    string Said, ExerciseDto Exercise,
    /// <summary>Nothing matched: a new custom exercise is created under the name that was said.</summary>
    bool IsNew, IReadOnlyList<SimilarExercise> Similar,
    IReadOnlyList<SetDto> Sets, WorkoutExerciseSummary? Previous,
    /// <summary>What Palier had to fill in, to be confirmed.</summary>
    IReadOnlyList<string> Assumptions,
    /// <summary>What looks like a slip of the tongue.</summary>
    IReadOnlyList<string> Warnings,
    IReadOnlyList<RecordDto> Records, ProgressionDto? Next,
    /// <summary>The number of reps that was probably meant, when the one given looks like a slip.</summary>
    int? SuggestedReps = null);

public sealed record WorkoutExerciseSummary(DateOnly Date, IReadOnlyList<SetDto> Sets);

public sealed record LogResultDto(bool Saved, DateOnly Date, IReadOnlyList<LoggedExerciseDto> Exercises, WorkoutDto? Workout);

// ── Progression ────────────────────────────────────────────────────────────

public sealed record ProgressionDto(
    Guid ExerciseId, string Name, Muscle Muscle, Equipment Equipment,
    ProgressionStatus Status, ProgressionAction Action, string Headline, string Reason,
    decimal CurrentWeightKg, IReadOnlyList<int> CurrentReps, decimal NextWeightKg, decimal StepKg,
    int TargetRepsMin, int TargetRepsMax, int ExpectedReps, int Sets,
    DateOnly Since, int DaysAtWeight, int ReviewDays, int SessionsAtWeight, DateOnly DueOn,
    DateOnly LastDate, int DaysSinceLast, bool BigJump, decimal E1RmKg,
    string? Note, bool Muted, DateOnly? SnoozedUntil,
    /// <summary>The advice on DueOn if nothing changes until then, for reminders scheduled on the phone.</summary>
    string HeadlineWhenDue, decimal WeightWhenDueKg,
    /// <summary>The training plan decides, not the two-week rule.</summary>
    bool Planned = false)
{
    /// <summary>Belongs in the "go heavier" list and may trigger a reminder.</summary>
    public bool NeedsAttention =>
        SnoozedUntil is null && !Muted &&
        Status is ProgressionStatus.Due or ProgressionStatus.Ready or ProgressionStatus.Stalled;
}

public sealed record BoardDto(DateOnly Today, IReadOnlyList<ProgressionDto> Exercises, WorkoutDto? LastWorkout, int SessionsThisWeek);

public sealed record SessionPointDto(DateOnly Date, decimal TopWeightKg, IReadOnlyList<SetDto> Sets, decimal VolumeKg, decimal E1RmKg);

/// <summary>A stay at one weight: one tread of the staircase.</summary>
public sealed record StepDto(DateOnly From, DateOnly To, decimal WeightKg, int Sessions);

public sealed record ExerciseDetailDto(
    ExerciseDto Exercise, ProgressionDto? Progression, IReadOnlyList<SessionPointDto> Sessions,
    IReadOnlyList<StepDto> Steps, IReadOnlyList<RecordDto> Records,
    /// <summary>Instructions of an added exercise, in the language of the account.</summary>
    IReadOnlyList<string> HowTo,
    /// <summary>A page elsewhere that shows it moving.</summary>
    string? AnimationUrl,
    /// <summary>Who to name under the photo, and the page it is from. Null when an admin took it.</summary>
    string? PictureCredit, string? PicturePage);

// ── Stats ──────────────────────────────────────────────────────────────────

public sealed record WeekDto(DateOnly Start, int Sessions, int Sets, decimal VolumeKg);

public sealed record MuscleDto(Muscle Muscle, decimal SetsThisWeek, decimal WeeklyAverage);

public sealed record DayDto(DateOnly Date, int Sets);

public sealed record ClimbDto(DateOnly Date, Guid ExerciseId, string Name, decimal FromKg, decimal ToKg);

public sealed record StatsDto(
    DateOnly Today, IReadOnlyList<WeekDto> Weeks, IReadOnlyList<MuscleDto> Muscles, IReadOnlyList<DayDto> Days,
    int StreakWeeks, int WeeklySessionsGoal, int TotalWorkouts, decimal TotalVolumeKg,
    IReadOnlyList<ClimbDto> Climbs, int ClimbsLast30Days, IReadOnlyList<RecordDto> Records);

// ── Push ───────────────────────────────────────────────────────────────────

public sealed record PushKeyDto(bool Enabled, string? PublicKey);

public sealed record PushSubscriptionRequest(string Endpoint, string P256dh, string Auth);

public sealed record PushUnsubscribeRequest(string Endpoint);

public sealed record PushMessage(string Title, string Body, string Url, string Tag);

public sealed record ReminderRunDto(int UsersChecked, int UsersNotified, int ExercisesDue);
