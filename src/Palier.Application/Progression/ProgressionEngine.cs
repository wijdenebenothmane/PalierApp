namespace Palier.Application.Progression;

/// <summary>
/// Decides what to do next on one exercise. Two ways to earn more weight:
/// <list type="bullet">
/// <item>time: the review period (14 days by default) has passed at the same weight;</item>
/// <item>reps: every top set reached the end of the rep range, whatever the date.</item>
/// </list>
/// Pure function of the history, so the app, the MCP tools and the reminders can never disagree.
/// </summary>
public static class ProgressionEngine
{
    private const int MinStaleDays = 28;
    private const int LongBreakDays = 56;
    private const int StallSessions = 3;
    private const decimal BigJumpShare = 0.12m;

    public static ProgressionResult? Evaluate(IEnumerable<SessionPoint> history, ProgressionRules rules, DateOnly today)
    {
        var sessions = history.Where(s => s.Sets.Count > 0 && s.Date <= today).OrderBy(s => s.Date).ToList();
        if (sessions.Count == 0) return null;

        var last = sessions[^1];
        var weight = last.TopWeightKg;
        var run = Enumerable.Reverse(sessions).TakeWhile(s => s.TopWeightKg == weight).Reverse().ToList();
        var since = run[0].Date;
        var dueOn = since.AddDays(rules.ReviewDays);
        var daysAtWeight = today.DayNumber - since.DayNumber;
        var daysSinceLast = today.DayNumber - last.Date.DayNumber;

        var topSets = last.TopSets.ToList();
        var reps = topSets.Select(s => s.Reps).ToList();
        var averageReps = reps.Average();
        var e1Rm = last.BestE1Rm;
        var bodyweight = weight == 0;

        ProgressionResult Result(ProgressionStatus status, ProgressionAction action, decimal next, int min, int max)
        {
            var share = weight > 0 ? (next - weight) / weight : 0;
            return new(status, action, weight, reps, next, min, max,
                next > 0 && !bodyweight ? Math.Min(OneRepMax.RepsAt(next, e1Rm), rules.RepMax) : min,
                last.Sets.Count, since, daysAtWeight, run.Count, dueOn, last.Date, daysSinceLast,
                action == ProgressionAction.AddWeight && share > BigJumpShare, e1Rm);
        }

        // Away too long: the old numbers no longer describe today.
        if (daysSinceLast > Math.Max(MinStaleDays, rules.ReviewDays * 2))
        {
            var resume = daysSinceLast > LongBreakDays ? RoundDown(weight * 0.9m, rules.StepKg) : weight;
            return Result(ProgressionStatus.Comeback, ProgressionAction.Resume, resume, rules.RepMin, rules.RepMax);
        }

        // Numbers Palier filled in itself cannot earn a step.
        var earned = reps.All(r => r >= rules.RepMax) && topSets.All(s => !s.IsAssumed);
        var due = today >= dueOn;
        var heavier = weight + Step(weight, rules.StepKg);

        if (earned)
            return Result(due ? ProgressionStatus.Due : ProgressionStatus.Ready,
                ProgressionAction.AddWeight, heavier, rules.RepMin, rules.RepMax);

        if (due)
        {
            var tooHeavy = averageReps < rules.RepMin;
            if (tooHeavy && run.Count >= StallSessions && !IsImproving(run))
                return Result(ProgressionStatus.Stalled, ProgressionAction.Deload,
                    RoundDown(weight * 0.9m, rules.StepKg), rules.RepMin, rules.RepMax);

            // Below the range, or no weight to add yet: progress is one more rep, at the same load.
            if (tooHeavy || bodyweight)
                return Result(ProgressionStatus.Due, ProgressionAction.AddReps, weight, NextRep(), rules.RepMax);

            return Result(ProgressionStatus.Due, ProgressionAction.AddWeight, heavier, rules.RepMin, rules.RepMax);
        }

        return Result(ProgressionStatus.Building, ProgressionAction.AddReps, weight, NextRep(), rules.RepMax);

        int NextRep() => Math.Min(rules.RepMax, Math.Max(reps.Min() + 1, Math.Min(rules.RepMin, reps.Min() + 2)));
    }

    /// <summary>One step on the equipment, or several on heavy lifts so that the jump is around 2.5 %.</summary>
    private static decimal Step(decimal weight, decimal step) =>
        step * Math.Max(1, Math.Floor(weight * 0.025m / step));

    private static decimal RoundDown(decimal weight, decimal step) =>
        Math.Max(0, Math.Floor(weight / step) * step);

    private static bool IsImproving(IReadOnlyList<SessionPoint> run) =>
        run[^1].TopSets.Sum(s => s.Reps) > run[0].TopSets.Sum(s => s.Reps);
}
