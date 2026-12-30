using Palier.Application.Interfaces;
using Palier.Domain.Entities;
using Palier.Domain.Enums;

namespace Palier.Application.Planning;

/// <summary>What one exercise of the plan asks for on one day.</summary>
public sealed record PlanTarget(IReadOnlyList<decimal> WeightsKg, int Reps);

/// <summary>The weights an exercise climbs from, and since when.</summary>
/// <param name="FromLog">Taken from what was lifted, because the plan asked for more.</param>
public sealed record PlanStart(DateOnly On, IReadOnlyList<decimal> WeightsKg, bool FromLog);

/// <summary>
/// Turns the weekly plan into dated sessions and weights. The rule: a period (4 weeks, say) in which the exercise was
/// completed at least every other time earns one step on every set; otherwise the weight holds and the period is tried again.
/// What is still to come is worked out as if every period will be earned.
/// The first session decides where it starts: somebody who lifts less than planned goes on from what they lifted.
/// Pure function of the plan and the history, so the app, Claude and the reminders can never disagree.
/// </summary>
public sealed class PlanSchedule(Plan plan, DateOnly today, Func<Guid, IReadOnlyList<HistoryRow>> history)
{
    /// <summary>Bodyweight exercises gain this many reps at most.</summary>
    private const int MaxExtraReps = 10;
    private readonly Dictionary<Guid, int[]> _levels = [];
    private readonly Dictionary<Guid, PlanStart> _starts = [];
    private readonly Dictionary<DateOnly, Guid?> _moves = plan.Moves.ToDictionary(m => m.Date, m => m.PlanDayId);

    public Plan Plan => plan;
    public DateOnly Today => today;
    public DateOnly FirstMonday { get; } = Monday(plan.StartsOn);
    public DateOnly EndsOn => FirstMonday.AddDays(plan.Weeks * 7 - 1);
    public int Periods => (plan.Weeks + plan.StepWeeks - 1) / plan.StepWeeks;

    public static DateOnly Monday(DateOnly date) => date.AddDays(-(((int)date.DayOfWeek + 6) % 7));

    /// <summary>From 0.</summary>
    public int Week(DateOnly date) => (Monday(date).DayNumber - FirstMonday.DayNumber) / 7;
    public int Period(DateOnly date) => Week(date) / plan.StepWeeks;
    public DateOnly PeriodStart(int period) => FirstMonday.AddDays(period * plan.StepWeeks * 7);

    public PlanDay? DayOn(DateOnly date) =>
        date < plan.StartsOn || date > EndsOn ? null
        : _moves.TryGetValue(date, out var moved) ? plan.Days.FirstOrDefault(d => d.Id == moved)
        : UsualDay(date);

    /// <summary>The fixed week as it now stands, or will once a change takes effect.</summary>
    public IEnumerable<PlanDay> Weekdays => plan.Days.Where(d => !d.Own && d.Until is null);

    /// <summary>What the fixed week has on that weekday.</summary>
    public PlanDay? UsualDay(DateOnly date) => plan.Days.FirstOrDefault(d => d.Weekday == date.DayOfWeek && d.IsActive(date));

    /// <summary>The day of the fixed week that this session is, or takes the place of.</summary>
    public PlanDay? Origin(PlanDay? day) => day is { Own: true } ? plan.Days.FirstOrDefault(d => d.Id == day.InsteadOfId) : day;

    /// <summary>Puts a session, or rest, on one date only.</summary>
    public void Place(DateOnly date, PlanDay? day)
    {
        plan.Moves.RemoveAll(m => m.Date == date);
        _moves.Remove(date);
        if (day == UsualDay(date)) return;
        plan.Moves.Add(new() { PlanId = plan.Id, Plan = plan, Date = date, PlanDayId = day?.Id, PlanDay = day });
        _moves[date] = day?.Id;
    }

    /// <summary>Drops the sessions made for one date that no date has any more.</summary>
    public void Tidy()
    {
        foreach (var gone in plan.Days.Where(d => d.Own && plan.Moves.All(m => m.PlanDayId != d.Id)).ToList())
        {
            plan.Skips.RemoveAll(s => gone.Exercises.Any(e => e.Id == s.ItemId) || gone.Cardio.Any(c => c.Id == s.ItemId));
            plan.Days.Remove(gone);
        }
    }

    public bool IsSkipped(Guid itemId, DateOnly date) => plan.Skips.Any(s => s.ItemId == itemId && s.Date == date);

    public static List<PlanExercise> Exercises(PlanDay day, DateOnly date) =>
        [.. day.Exercises.Where(e => e.IsActive(date)).OrderBy(e => e.Position)];

    public static List<PlanCardio> Cardio(PlanDay day, DateOnly date) =>
        [.. day.Cardio.Where(e => e.IsActive(date)).OrderBy(e => e.Position)];

    /// <summary>Where each cardio stands among everything of that day, from 0.</summary>
    public static List<(PlanCardio Cardio, int At)> Placed(PlanDay day, DateOnly date)
    {
        var exercises = Exercises(day, date);
        return [.. Cardio(day, date).Select((c, i) => (c, i + exercises.Count(e => e.Position < c.Position)))];
    }

    /// <summary>Every date with a session, in order.</summary>
    public IEnumerable<(DateOnly Date, PlanDay Day)> Sessions()
    {
        for (var date = plan.StartsOn; date <= EndsOn; date = date.AddDays(1))
            if (DayOn(date) is { } day) yield return (date, day);
    }

    /// <summary>The exercise in the plan on that day, whichever weekday it falls on.</summary>
    public PlanExercise? Find(Guid exerciseId, DateOnly date) =>
        plan.Days.Where(d => d.IsActive(date)).SelectMany(d => d.Exercises).FirstOrDefault(e => e.ExerciseId == exerciseId && e.IsActive(date));

    public PlanTarget Target(PlanExercise e, DateOnly date) => date < Start(e).On ? new(e.WeightsKg, e.Reps) : TargetIn(e, Period(date));

    public PlanTarget TargetIn(PlanExercise e, int period)
    {
        if (e.PlanDay is { Own: true }) return new(e.WeightsKg, e.Reps);
        var start = Start(e);
        return period < Period(start.On) ? new(e.WeightsKg, e.Reps) : At(e, start.WeightsKg, Level(e, Math.Clamp(period, 0, Math.Max(0, Periods - 1))));
    }

    /// <summary>Where the exercise really starts: at the weights of the plan, or at what the first session showed when that was less.</summary>
    public PlanStart Start(PlanExercise e)
    {
        if (!_starts.TryGetValue(e.Id, out var start)) _starts[e.Id] = start = FindStart(e);
        return start;
    }

    private PlanStart FindStart(PlanExercise e)
    {
        var asPlanned = new PlanStart(e.From, e.WeightsKg, false);
        var first = history(e.ExerciseId).Where(r => !r.IsWarmup && r.Date >= e.From).GroupBy(r => r.Date).MinBy(g => g.Key);
        if (first is null || e.WeightsKg.All(w => w == 0)) return asPlanned;

        // Less is harder where the machine helps.
        var assisted = e.StepKg < 0;
        var did = assisted ? first.Min(r => r.WeightKg) : first.Max(r => r.WeightKg);
        if (did == 0 && !assisted) return asPlanned;
        // A session under way has its lighter sets first: two sets done compare with the two lightest.
        var asked = (assisted ? e.WeightsKg.OrderDescending() : e.WeightsKg.Order()).ElementAt(Math.Min(first.Count(), e.WeightsKg.Length) - 1);
        if (assisted ? did <= asked : did >= asked) return asPlanned;

        var least = assisted ? 0 : Math.Min(did, e.Exercise?.Equipment == Equipment.Barbell ? StartingWeights.Bar : e.StepKg);
        return new(first.Key, [.. e.WeightsKg.Select(w => Math.Max(least, w + did - asked))], true);
    }

    /// <summary>Whether this day is in the first period at a weight just earned.</summary>
    public bool IsRaised(PlanExercise e, DateOnly date)
    {
        var period = Period(date);
        if (period <= Period(Start(e).On)) return false;
        var (now, before) = (TargetIn(e, period), TargetIn(e, period - 1));
        return now.Reps != before.Reps || !now.WeightsKg.SequenceEqual(before.WeightsKg);
    }

    /// <summary>Weights stop at twice what they were: nobody doubles more than that on one plan, and new weights can be entered at any time.</summary>
    private static PlanTarget At(PlanExercise e, IReadOnlyList<decimal> weights, int level)
    {
        if (weights.All(w => w == 0)) return new(weights, e.Reps + Math.Min(level, MaxExtraReps));
        if (e.StepKg > 0) level = Math.Min(level, Math.Max(1, (int)(weights.Max() / e.StepKg)));
        return new([.. weights.Select(w => Math.Max(0, w + e.StepKg * level))], e.Reps);
    }

    /// <summary>Steps earned before a period begins.</summary>
    private int Level(PlanExercise e, int period)
    {
        if (!_levels.TryGetValue(e.Id, out var levels)) _levels[e.Id] = levels = Climb(e);
        return levels[Math.Clamp(period, 0, levels.Length - 1)];
    }

    private int[] Climb(PlanExercise e)
    {
        var levels = new int[Periods + 1];
        var start = Start(e);
        var first = Math.Max(0, Period(start.On));
        var current = Period(today);
        var days = history(e.ExerciseId).Where(r => !r.IsWarmup && r.Date >= e.From).GroupBy(r => r.Date).ToList();
        for (var p = first; p < Periods; p++)
            levels[p + 1] = levels[p] + (p >= current || IsEarned(e, p, At(e, start.WeightsKg, levels[p]), days) ? 1 : 0);
        return levels;
    }

    private bool IsEarned(PlanExercise e, int period, PlanTarget target, List<IGrouping<DateOnly, HistoryRow>> days)
    {
        var (from, to) = (PeriodStart(period), PeriodStart(period + 1));
        var planned = 0;
        for (var date = Max(from, e.From); date < to; date = date.AddDays(1))
            if (DayOn(date)?.Exercises.Any(x => x.ExerciseId == e.ExerciseId && x.IsActive(date)) == true) planned++;
        // Any day counts, not only the planned one: Monday's session done on Tuesday was done.
        var done = days.Count(d => d.Key >= from && d.Key < to && IsComplete(target, e.StepKg, d));
        return planned > 0 && done * 2 >= planned;
    }

    public static bool IsComplete(PlanTarget target, decimal step, IEnumerable<HistoryRow> sets)
    {
        var good = sets.Where(s => s.Reps >= target.Reps).Select(s => s.WeightKg);
        // The hardest against the hardest: the order of the sets does not matter.
        var did = (step < 0 ? good.Order() : good.OrderDescending()).ToList();
        var asked = (step < 0 ? target.WeightsKg.Order() : target.WeightsKg.OrderDescending()).ToList();
        return did.Count >= asked.Count && asked.Select((w, i) => step < 0 ? did[i] <= w : did[i] >= w).All(ok => ok);
    }

    private static DateOnly Max(DateOnly a, DateOnly b) => a > b ? a : b;
}
