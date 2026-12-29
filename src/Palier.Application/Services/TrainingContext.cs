using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Parsing;
using Palier.Application.Planning;
using Palier.Application.Progression;
using Palier.Domain.Entities;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

/// <summary>Everything needed to reason about one user's training, loaded once per request.</summary>
public sealed class TrainingContext
{
    private readonly Dictionary<Guid, Exercise> _exercises;
    private readonly Dictionary<Guid, UserExercise> _settings;
    private readonly Dictionary<Guid, List<SessionPoint>> _sessions;
    private readonly Dictionary<Guid, List<HistoryRow>> _rows;
    private ExerciseMatcher? _matcher;

    public TrainingContext(User user, DateOnly today, List<Exercise> exercises, List<UserExercise> settings, List<HistoryRow> history, Plan? plan = null, List<CardioEntry>? cardio = null)
    {
        Cardio = cardio ?? [];
        User = user;
        Today = today;
        _exercises = exercises.ToDictionary(e => e.Id);
        _settings = settings.ToDictionary(s => s.ExerciseId);
        _rows = history.GroupBy(r => r.ExerciseId).ToDictionary(g => g.Key, g => g.OrderBy(r => r.Date).ThenBy(r => r.Position).ToList());
        _sessions = _rows.ToDictionary(kv => kv.Key, kv => ToSessions(kv.Value));
        Schedule = plan is null ? null : new(plan, today, Rows);
    }

    /// <summary>Null without a plan.</summary>
    public PlanSchedule? Schedule { get; }
    /// <summary>Everything done on the cardio machines.</summary>
    public IReadOnlyList<CardioEntry> Cardio { get; }
    /// <summary>From the plan, or a usual one.</summary>
    public decimal BodyWeightKg => Schedule?.Plan.BodyWeightKg ?? CardioEnergy.UsualWeightKg;
    public User User { get; }
    public DateOnly Today { get; }
    public IEnumerable<Exercise> Exercises => _exercises.Values;
    public IEnumerable<Guid> TrainedExerciseIds => _sessions.Where(kv => kv.Value.Count > 0).Select(kv => kv.Key);

    public ExerciseMatcher Matcher =>
        _matcher ??= new(_exercises.Values, _settings.ToDictionary(kv => kv.Key, kv => kv.Value.Aliases));

    public Exercise? Find(Guid id) => _exercises.GetValueOrDefault(id);

    public Exercise Require(Guid id) =>
        Find(id) ?? throw new NotFoundException(T("Exercise not found.", "Exercice introuvable."));

    public UserExercise? Settings(Guid id) => _settings.GetValueOrDefault(id);

    public IReadOnlyList<SessionPoint> Sessions(Guid exerciseId) => _sessions.GetValueOrDefault(exerciseId) ?? [];

    public IReadOnlyList<HistoryRow> Rows(Guid exerciseId) => _rows.GetValueOrDefault(exerciseId) ?? [];

    public bool HasTrained(DateOnly date) => _sessions.Values.Any(s => s.Any(x => x.Date == date));

    /// <summary>Working sets of an exercise on one day.</summary>
    public int SetsDone(Guid exerciseId, DateOnly date) => Sessions(exerciseId).FirstOrDefault(s => s.Date == date)?.Sets.Count ?? 0;

    public ProgressionRules Rules(Exercise e)
    {
        var s = Settings(e.Id);
        var min = s?.RepMin ?? e.RepMin;
        return new(min, Math.Max(min, s?.RepMax ?? e.RepMax), s?.StepKg ?? e.StepKg, s?.ReviewDays ?? User.ReviewDays, e.Equipment);
    }

    public ProgressionDto? Progression(Exercise e, IEnumerable<SessionPoint>? sessions = null)
    {
        var rules = Rules(e);
        var history = (sessions ?? Sessions(e.Id)).ToList();
        if (ProgressionEngine.Evaluate(history, rules, Today) is not { } p) return null;
        var due = p.Status == ProgressionStatus.Building ? ProgressionEngine.Evaluate(history, rules, p.DueOn)! : p;

        var s = Settings(e.Id);
        if (Schedule is not null && PlanProgress.Of(Schedule, e.Id, p) is { } planned)
            return new(e.Id, e.Name(Current), e.Muscle, e.Equipment, planned.Now.Status, planned.Now.Action,
                ProgressionText.Headline(planned.Now), planned.Reason,
                planned.Now.CurrentWeightKg, planned.Now.CurrentReps, planned.Now.NextWeightKg, planned.StepKg > 0 ? planned.StepKg : rules.StepKg,
                planned.Now.TargetRepsMin, planned.Now.TargetRepsMax, planned.Now.ExpectedReps, planned.Now.Sets,
                planned.Now.Since, planned.Now.DaysAtWeight, Schedule.Plan.StepWeeks * 7, planned.Now.SessionsAtWeight, planned.Now.DueOn,
                planned.Now.LastDate, planned.Now.DaysSinceLast, false, planned.Now.E1RmKg,
                s?.Note, s?.Muted ?? false, s?.SnoozedUntil > Today ? s.SnoozedUntil : null,
                ProgressionText.Headline(planned.WhenDue), planned.WhenDue.NextWeightKg, Planned: true);

        return new(e.Id, e.Name(Current), e.Muscle, e.Equipment, p.Status, p.Action,
            ProgressionText.Headline(p), ProgressionText.Reason(p, rules),
            p.CurrentWeightKg, p.CurrentReps, p.NextWeightKg, rules.StepKg,
            p.TargetRepsMin, p.TargetRepsMax, p.ExpectedReps, p.Sets,
            p.Since, p.DaysAtWeight, rules.ReviewDays, p.SessionsAtWeight, p.DueOn,
            p.LastDate, p.DaysSinceLast, p.BigJump, p.E1RmKg,
            s?.Note, s?.Muted ?? false, s?.SnoozedUntil > Today ? s.SnoozedUntil : null,
            ProgressionText.Headline(due), due.NextWeightKg);
    }

    public ExerciseDto ToDto(Exercise e)
    {
        var s = Settings(e.Id);
        var rules = Rules(e);
        var sessions = Sessions(e.Id);
        return new(e.Id, e.Slug, e.Name(Current), e.NameEn, e.NameFr, e.Muscle, e.SecondaryMuscles, e.Equipment,
            rules.RepMin, rules.RepMax, rules.StepKg, rules.ReviewDays,
            s?.Aliases ?? [], s?.Note, s?.Muted ?? false, s?.SnoozedUntil > Today ? s.SnoozedUntil : null,
            e.OwnerId is not null, sessions.Count, sessions.Count > 0 ? sessions[^1].Date : null,
            e.IsShared, e.PictureVersion, Effort.Met(e));
    }

    /// <summary>Warm-ups never count towards progress.</summary>
    public static List<SessionPoint> ToSessions(IEnumerable<HistoryRow> rows) =>
        [.. rows.Where(r => !r.IsWarmup).GroupBy(r => r.Date).OrderBy(g => g.Key)
            .Select(g => new SessionPoint(g.Key, [.. g.OrderBy(r => r.Position).Select(r => new SetPoint(r.WeightKg, r.Reps, r.IsAssumed))]))];
}

public sealed class TrainingContextLoader(
    IUserRepository users, IExerciseRepository exercises, IWorkoutRepository workouts, IPlanRepository plans,
    ICardioRepository cardio, TimeProvider clock)
{
    public async Task<TrainingContext> LoadAsync(Guid userId, CancellationToken ct, Guid? exerciseId = null) =>
        await LoadAsync(await users.GetAsync(userId, ct) ?? throw new UnauthorizedException(), ct, exerciseId);

    public async Task<TrainingContext> LoadAsync(User user, CancellationToken ct, Guid? exerciseId = null) =>
        new(user, Today(user), await exercises.ListVisibleAsync(user.Id, ct), await exercises.ListSettingsAsync(user.Id, ct),
            await workouts.HistoryAsync(user.Id, exerciseId, ct), await plans.GetAsync(user.Id, ct), await cardio.ListAsync(user.Id, ct));

    public DateOnly Today(User user) => DateOnly.FromDateTime(LocalNow(user));

    public DateTime LocalNow(User user)
    {
        var now = clock.GetUtcNow();
        return TimeZoneInfo.TryFindSystemTimeZoneById(user.TimeZone, out var zone)
            ? TimeZoneInfo.ConvertTime(now, zone).DateTime
            : now.UtcDateTime;
    }
}
