using Palier.Application.Progression;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Planning;

/// <summary>What comes next on an exercise of the plan: the plan decides, in place of the two-week rule.</summary>
public sealed record PlanProgress(ProgressionResult Now, ProgressionResult WhenDue, string Reason, decimal StepKg)
{
    /// <summary>Null when the plan does not cover this exercise today.</summary>
    public static PlanProgress? Of(PlanSchedule schedule, Guid exerciseId, ProgressionResult p)
    {
        var today = schedule.Today;
        if (today < schedule.Plan.StartsOn || today > schedule.EndsOn || schedule.Find(exerciseId, today) is not { } e) return null;

        var period = schedule.Period(today);
        var last = period + 1 >= schedule.Periods;
        var begin = schedule.Start(e);
        var since = schedule.PeriodStart(period) is var start && start > begin.On ? start : begin.On;
        var dueOn = last ? schedule.EndsOn.AddDays(1) : schedule.PeriodStart(period + 1);
        var (now, next) = (schedule.TargetIn(e, period), schedule.TargetIn(e, period + 1));

        ProgressionResult At(PlanTarget target, decimal current)
        {
            var heaviest = target.WeightsKg.Max();
            var up = e.StepKg > 0 && heaviest > current;
            return p with
            {
                Status = up ? ProgressionStatus.Due : ProgressionStatus.Building, Action = up ? ProgressionAction.AddWeight : ProgressionAction.AddReps,
                NextWeightKg = heaviest, TargetRepsMin = target.Reps, TargetRepsMax = target.Reps, ExpectedReps = target.Reps, Sets = target.WeightsKg.Count,
                Since = since, DaysAtWeight = today.DayNumber - since.DayNumber, DueOn = dueOn, BigJump = false
            };
        }

        var (first, then) = (At(now, p.CurrentWeightKg), At(next, now.WeightsKg.Max()));
        var reason = first.Status == ProgressionStatus.Due
            ? T($"Your plan asks for {Sets(now)} at the moment.", $"Votre planning demande {Sets(now)} en ce moment.")
            : last || now.Reps == next.Reps && now.WeightsKg.SequenceEqual(next.WeightsKg)
                ? T($"Your plan stays at {Sets(now)}.", $"Votre planning reste à {Sets(now)}.")
                : T($"Complete it at least every other time and your plan goes to {Sets(next)}.", $"Validez-le au moins une fois sur deux et votre planning passe à {Sets(next)}.");
        if (begin.FromLog && schedule.Period(begin.On) == period)
            reason = T($"Your plan now starts from what you lifted, {Sets(new(begin.WeightsKg, e.Reps))}. ", $"Votre planning part maintenant de ce que vous avez soulevé, {Sets(new(begin.WeightsKg, e.Reps))}. ") + reason;
        return new(first, then, reason, e.StepKg);
    }

    /// <summary>"8, 10, 12 kg", or "15 reps" without weight.</summary>
    private static string Sets(PlanTarget t) =>
        t.WeightsKg.All(w => w == 0) ? $"{t.Reps} reps" : $"{(t.WeightsKg.Distinct().Count() == 1 ? Kg(t.WeightsKg[0]) : string.Join(" - ", t.WeightsKg.Select(Kg)))} kg";
}
