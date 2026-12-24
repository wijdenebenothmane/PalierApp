using Palier.Application.Progression;
using Palier.Domain.Enums;

namespace Palier.Tests;

public class ProgressionEngineTests
{
    private static readonly DateOnly Start = new(2026, 11, 2);
    private static readonly ProgressionRules Cable = new(8, 12, 2.5m, 14, Equipment.Cable);

    private static SessionPoint On(int day, decimal weight, params int[] reps) =>
        new(Start.AddDays(day), [.. reps.Select(r => new SetPoint(weight, r))]);

    private static ProgressionResult Evaluate(int today, params SessionPoint[] sessions) =>
        ProgressionEngine.Evaluate(sessions, Cable, Start.AddDays(today))!;

    [Fact]
    public void Two_weeks_at_the_same_weight_means_go_heavier()
    {
        var p = Evaluate(14, On(0, 60, 10, 10, 10), On(7, 60, 10, 10, 10));
        Assert.Equal(ProgressionStatus.Due, p.Status);
        Assert.Equal(ProgressionAction.AddWeight, p.Action);
        Assert.Equal(62.5m, p.NextWeightKg);
        Assert.Equal(14, p.DaysAtWeight);
    }

    [Fact]
    public void One_session_is_enough_once_two_weeks_have_passed() =>
        Assert.Equal(ProgressionStatus.Due, Evaluate(14, On(0, 60, 10, 10, 10)).Status);

    [Fact]
    public void Day_thirteen_is_too_early()
    {
        var p = Evaluate(13, On(0, 60, 10, 10, 10));
        Assert.Equal(ProgressionStatus.Building, p.Status);
        Assert.Equal(Start.AddDays(14), p.DueOn);
        Assert.Equal(11, p.TargetRepsMin);
    }

    [Fact]
    public void Topping_the_rep_range_earns_the_step_early()
    {
        var p = Evaluate(3, On(0, 60, 12, 12, 12));
        Assert.Equal(ProgressionStatus.Ready, p.Status);
        Assert.Equal(62.5m, p.NextWeightKg);
    }

    [Fact]
    public void Assumed_reps_cannot_earn_a_step()
    {
        var session = new SessionPoint(Start, [new(60, 12, IsAssumed: true)]);
        Assert.Equal(ProgressionStatus.Building, Evaluate(3, session).Status);
    }

    [Fact]
    public void Going_heavier_restarts_the_clock()
    {
        var p = Evaluate(20, On(0, 60, 10, 10, 10), On(14, 62.5m, 9, 8, 8));
        Assert.Equal(ProgressionStatus.Building, p.Status);
        Assert.Equal(Start.AddDays(28), p.DueOn);
    }

    [Fact]
    public void Below_the_rep_range_asks_for_reps_not_weight()
    {
        var p = Evaluate(14, On(0, 40, 1, 1, 1));
        Assert.Equal(ProgressionStatus.Due, p.Status);
        Assert.Equal(ProgressionAction.AddReps, p.Action);
        Assert.Equal(40, p.NextWeightKg);
    }

    [Fact]
    public void Repeated_failure_suggests_a_deload()
    {
        var p = Evaluate(15, On(0, 60, 6, 6, 5), On(7, 60, 6, 5, 5), On(14, 60, 6, 5, 5));
        Assert.Equal(ProgressionStatus.Stalled, p.Status);
        Assert.Equal(52.5m, p.NextWeightKg);
    }

    [Fact]
    public void A_long_break_eases_back_in()
    {
        Assert.Equal(60, Evaluate(35, On(0, 60, 10, 10, 10)).NextWeightKg);
        var p = Evaluate(70, On(0, 60, 10, 10, 10));
        Assert.Equal(ProgressionStatus.Comeback, p.Status);
        Assert.Equal(52.5m, p.NextWeightKg);
    }

    [Fact]
    public void A_light_load_flags_the_jump()
    {
        var p = Evaluate(14, On(0, 10, 12, 10, 10));
        Assert.Equal(12.5m, p.NextWeightKg);
        Assert.True(p.BigJump);
    }

    [Fact]
    public void Heavy_lifts_move_by_more_than_one_small_step() =>
        Assert.Equal(205, Evaluate(14, On(0, 200, 10, 10)).NextWeightKg);

    [Fact]
    public void Bodyweight_progresses_with_reps_then_load()
    {
        var rules = new ProgressionRules(5, 10, 2.5m, 14, Equipment.Bodyweight);
        var reps = ProgressionEngine.Evaluate([On(0, 0, 8, 7, 7)], rules, Start.AddDays(14))!;
        Assert.Equal((ProgressionAction.AddReps, 8), (reps.Action, reps.TargetRepsMin));
        var load = ProgressionEngine.Evaluate([On(0, 0, 10, 10, 10)], rules, Start.AddDays(2))!;
        Assert.Equal((ProgressionAction.AddWeight, 2.5m), (load.Action, load.NextWeightKg));
    }

    [Fact]
    public void Back_off_sets_do_not_hide_the_top_weight()
    {
        var session = new SessionPoint(Start, [new(80, 8), new(80, 8), new(60, 15)]);
        var p = Evaluate(14, session);
        Assert.Equal(80, p.CurrentWeightKg);
        Assert.Equal(82.5m, p.NextWeightKg);
    }

    [Fact]
    public void No_history_means_no_advice() => Assert.Null(ProgressionEngine.Evaluate([], Cable, Start));
}
