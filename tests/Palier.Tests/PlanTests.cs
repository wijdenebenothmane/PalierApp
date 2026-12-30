using Palier.Application.Catalog;
using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Localization;
using Palier.Application.Planning;
using Palier.Application.Progression;
using Palier.Application.Services;
using Palier.Application.Validators;
using Palier.Domain.Entities;
using Palier.Domain.Enums;

namespace Palier.Tests;

/// <summary>The plan: who gets which exercise, when weights climb, and what ticking a set does.</summary>
public partial class PlanTests
{
    // A Monday.
    private static readonly DateOnly Start = new(2026, 3, 2);
    private static readonly Guid Curl = ExerciseCatalog.IdFor("dumbbell-curl"), Bench = ExerciseCatalog.IdFor("bench-press"), Squat = ExerciseCatalog.IdFor("squat"),
        PullUp = ExerciseCatalog.IdFor("pull-up"), Assisted = ExerciseCatalog.IdFor("assisted-pull-up"), Hammer = ExerciseCatalog.IdFor("hammer-curl");
    private readonly PlanDb _db = new(Start);
    private readonly PlanService _plans;
    private readonly ProgressService _progress;
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    public PlanTests()
    {
        Lang.Use("en");
        var loader = new TrainingContextLoader(_db, _db, _db, _db, _db, _db);
        _plans = new(_db, _db, _db, loader);
        _progress = new(_db, loader);
    }

    private static PlanExerciseInput Ask(Guid id, decimal step, params decimal[] weights) => new(id, weights, 10, step);
    private static PlanDayInput On(DayOfWeek day, params PlanExerciseInput[] exercises) => new(day, PlanFocus.Custom, [Muscle.Biceps], exercises);
    private static PlanRequest Request(params PlanDayInput[] days) =>
        new(PlanRoutine.Custom, days, 3, 10, 90, 1, true, TrainingLevel.Beginner, 80, 4, 52);

    /// <summary>Curls of 8, 10 and 12 kg every Monday, 2 kg more every four weeks.</summary>
    private Task<PlanDto> Curls() => _plans.CreateAsync(_db.Sam.Id, Request(On(DayOfWeek.Monday, Ask(Curl, 2, 8, 10, 12))), Ct);

    private async Task<PlanDateDto> Day(DateOnly date) => (await _plans.ListDatesAsync(_db.Sam.Id, date, date, Ct)).Single();
    private async Task<decimal[]> Weights(DateOnly date, int exercise = 0) => [.. (await Day(date)).Exercises[exercise].Sets.Select(s => s.WeightKg)];

    /// <summary>Ticks every set of the day, as asked.</summary>
    private async Task<PlanDateDto> Complete(DateOnly date)
    {
        _db.Today = date;
        var day = await Day(date);
        return await _plans.TickAsync(_db.Sam.Id, date, new([.. day.Exercises.Select(e => new TickExercise(e.ExerciseId, [.. e.Sets.Select(s => s with { Done = true })]))]), Ct);
    }

    [Fact]
    public async Task A_year_holds_every_session_of_its_weeks()
    {
        var plan = await _plans.CreateAsync(_db.Sam.Id, Request(On(DayOfWeek.Thursday, Ask(Bench, 2.5m, 40)), On(DayOfWeek.Monday, Ask(Curl, 2, 8, 10, 12))), Ct);
        Assert.Equal((104, Start.AddDays(363)), (plan.Sessions.Count, plan.EndsOn));
        Assert.Equal([DayOfWeek.Monday, DayOfWeek.Thursday], plan.Days.Select(d => d.Weekday));
        Assert.Equal((1, Start.AddDays(28)), (plan.Week, plan.NextStepOn));
        Assert.Equal(2, _db.Sam.WeeklySessionsGoal);
    }

    [Fact]
    public async Task Every_set_gains_a_step_after_a_completed_period()
    {
        await Curls();
        Assert.Equal([8, 10, 12], await Weights(Start));
        for (var week = 0; week < 4; week++) await Complete(Start.AddDays(7 * week));

        _db.Today = Start.AddDays(28);
        var day = await Day(Start.AddDays(28));
        Assert.Equal([10, 12, 14], day.Exercises[0].Sets.Select(s => s.WeightKg));
        Assert.True(day.Exercises[0].Raised);
        // What was done stays what it was.
        Assert.Equal([8, 10, 12], await Weights(Start));
    }

    [Theory]
    [InlineData(0, 8)]
    [InlineData(1, 8)]
    [InlineData(2, 10)]
    public async Task The_weight_holds_when_the_exercise_was_mostly_missed(int sessionsDone, int firstSet)
    {
        await Curls();
        for (var week = 0; week < sessionsDone; week++) await Complete(Start.AddDays(7 * week));
        _db.Today = Start.AddDays(28);
        Assert.Equal(firstSet, (await Weights(Start.AddDays(28)))[0]);
        // The rest of the year follows from there.
        Assert.Equal(firstSet + 2, (await Weights(Start.AddDays(56)))[0]);
    }

    [Fact]
    public async Task Fewer_reps_than_asked_do_not_earn_the_step()
    {
        await Curls();
        for (var week = 0; week < 4; week++)
        {
            _db.Today = Start.AddDays(7 * week);
            await _plans.TickAsync(_db.Sam.Id, _db.Today, new([new(Curl, [new(8, 10, true), new(10, 10, true), new(12, 7, true)])]), Ct);
        }
        _db.Today = Start.AddDays(28);
        Assert.Equal([8, 10, 12], await Weights(_db.Today));
    }

    [Fact]
    public async Task Weights_stop_at_twice_what_they_were()
    {
        await Curls();
        Assert.Equal([20, 22, 24], await Weights(Start.AddDays(7 * 48)));
    }

    [Fact]
    public async Task Bodyweight_gains_reps_and_the_assisted_machine_loses_help()
    {
        await _plans.CreateAsync(_db.Sam.Id, Request(On(DayOfWeek.Monday, Ask(PullUp, 2.5m, 0, 0), Ask(Assisted, -5, 40, 35, 30))), Ct);
        var later = await Day(Start.AddDays(28));
        Assert.Equal([11, 11], later.Exercises[0].Sets.Select(s => s.Reps));
        Assert.Equal([35, 30, 25], later.Exercises[1].Sets.Select(s => s.WeightKg));
        for (var week = 0; week < 4; week++) await Complete(Start.AddDays(7 * week));
        _db.Today = Start.AddDays(28);
        Assert.Equal([35, 30, 25], await Weights(_db.Today, 1));
    }

    [Fact]
    public async Task Ticking_writes_the_workout_and_unticking_takes_it_out()
    {
        await Curls();
        TickRequest Sets(bool a, bool b, bool c) => new([new(Curl, [new(8, 10, a), new(10, 10, b), new(12, 10, c)])]);

        // The second set alone stays the second one.
        var day = await _plans.TickAsync(_db.Sam.Id, Start, Sets(false, true, false), Ct);
        Assert.Equal([false, true, false], day.Exercises[0].Sets.Select(s => s.Done));
        Assert.Equal([false, true, false], (await Day(Start)).Exercises[0].Sets.Select(s => s.Done));
        Assert.Equal(10, Assert.Single(_db.Workouts.Single().Exercises.Single().Sets).WeightKg);

        for (var twice = 0; twice < 2; twice++) day = await _plans.TickAsync(_db.Sam.Id, Start, Sets(true, true, true), Ct);
        Assert.Equal(SessionStatus.Done, day.Status);
        Assert.Equal([8, 10, 12], _db.Workouts.Single().Exercises.Single().Sets.OrderBy(s => s.Position).Select(s => s.WeightKg));
        var plan = (await _plans.GetAsync(_db.Sam.Id, Ct))!;
        Assert.Equal(1, plan.SessionsDone);
        Assert.Equal((int)Math.Round(day.Exercises[0].KcalPerSet * 3), plan.KcalBurned);

        await _plans.TickAsync(_db.Sam.Id, Start, Sets(false, false, false), Ct);
        Assert.Empty(_db.Workouts);
    }

    [Fact]
    public async Task A_workout_logged_another_way_ticks_the_plan_and_extras_are_shown()
    {
        await Curls();
        _db.Log(Start, (Curl, [(8, 10), (10, 10)]), (Squat, [(60, 8)]));
        var day = await Day(Start);
        Assert.Equal([true, true, false], day.Exercises[0].Sets.Select(s => s.Done));
        Assert.Equal((Squat, false), (day.Exercises[1].ExerciseId, day.Exercises[1].Planned));
    }

    [Fact]
    public async Task Only_a_session_that_has_come_can_be_ticked()
    {
        await Curls();
        await Assert.ThrowsAsync<ValidationException>(() => _plans.TickAsync(_db.Sam.Id, Start.AddDays(7), new([new(Curl, [new(8, 10, true)])]), Ct));
        await Assert.ThrowsAsync<NotFoundException>(() => _plans.TickAsync(_db.Sam.Id, Start, new([new(Squat, [new(8, 10, true)])]), Ct));
    }

    [Fact]
    public async Task Changing_a_day_leaves_the_past_alone()
    {
        await Curls();
        await Complete(Start);
        _db.Today = Start.AddDays(2);
        var plan = await _plans.SaveDayAsync(_db.Sam.Id, DayOfWeek.Monday, new([Ask(Bench, 2.5m, 40, 40), Ask(Hammer, 2, 10)]), Ct);

        Assert.Equal([Bench, Hammer], plan.Days[0].Exercises.Select(e => e.ExerciseId));
        Assert.Equal([Curl], (await Day(Start)).Exercises.Select(e => e.ExerciseId));
        Assert.Equal(SessionStatus.Done, plan.Sessions[0].Status);
        Assert.Equal([Bench, Hammer], (await Day(Start.AddDays(7))).Exercises.Select(e => e.ExerciseId));
    }

    [Fact]
    public async Task New_weights_follow_the_exercise_to_its_other_days_and_climb_from_there()
    {
        await _plans.CreateAsync(_db.Sam.Id, Request(On(DayOfWeek.Monday, Ask(Curl, 2, 8, 10, 12)), On(DayOfWeek.Friday, Ask(Curl, 2, 8, 10, 12))), Ct);
        _db.Today = Start.AddDays(26); // the Saturday before the step: Monday already shows the next period
        var plan = (await _plans.GetAsync(_db.Sam.Id, Ct))!;
        Assert.Equal([10, 12, 14], plan.Days[0].Exercises[0].WeightsKg);

        plan = await _plans.SaveDayAsync(_db.Sam.Id, DayOfWeek.Monday, new([Ask(Curl, 2, 14, 16, 18)]), Ct);
        Assert.All(plan.Days, d => Assert.Equal([14, 16, 18], d.Exercises[0].WeightsKg));
        Assert.Equal([16, 18, 20], await Weights(Start.AddDays(56)));
        Assert.Equal([16, 18, 20], await Weights(Start.AddDays(60)));
    }

    [Fact]
    public async Task Saving_a_day_as_it_is_changes_nothing()
    {
        await Curls();
        for (var week = 0; week < 4; week++) await Complete(Start.AddDays(7 * week));
        _db.Today = Start.AddDays(30);
        await _plans.SaveDayAsync(_db.Sam.Id, DayOfWeek.Monday, new([Ask(Curl, 2, 10, 12, 14)]), Ct);
        Assert.Equal(Start, Assert.Single(_db.Plan!.Days[0].Exercises).From);
    }

    [Fact]
    public async Task The_board_follows_the_plan_and_not_the_two_week_rule()
    {
        await Curls();
        for (var week = 0; week < 4; week++) await Complete(Start.AddDays(7 * week));

        // Three weeks at one weight would be due without a plan.
        var before = (await _progress.GetBoardAsync(_db.Sam.Id, Ct)).Exercises.Single();
        Assert.Equal((false, true, Start.AddDays(28)), (before.NeedsAttention, before.Planned, before.DueOn));
        Assert.Equal((12, 14), (before.NextWeightKg, before.WeightWhenDueKg));

        _db.Today = Start.AddDays(28);
        var due = (await _progress.GetBoardAsync(_db.Sam.Id, Ct)).Exercises.Single();
        Assert.Equal((true, 12, 14), (due.NeedsAttention, due.CurrentWeightKg, due.NextWeightKg));
        Assert.Equal("Go up to 14 kg", due.Headline);
    }

    [Fact]
    public async Task The_draft_fills_every_day_from_what_was_chosen()
    {
        Guid[] chosen = [.. ExerciseCatalog.All.Select(e => e.Id)];
        var push = new PlanDayInput(DayOfWeek.Monday, PlanFocus.Push, [Muscle.Chest, Muscle.Shoulders, Muscle.Triceps]);
        var draft = await _plans.DraftAsync(_db.Sam.Id, Request(push, push with { Weekday = DayOfWeek.Thursday }, new(DayOfWeek.Friday, PlanFocus.Back, [Muscle.Back])) with { ExerciseIds = chosen }, Ct);

        Assert.Null(_db.Plan);
        Assert.Equal([6, 6, 5], draft.Days.Select(d => d.Exercises.Count));
        // The second push day brings other exercises.
        Assert.Empty(draft.Days[0].Exercises.Select(e => e.ExerciseId).Intersect(draft.Days[1].Exercises.Select(e => e.ExerciseId)));
        Assert.All(draft.Days, d => Assert.InRange(d.Kcal, 100, 500));
        var bench = draft.Days[0].Exercises.Single(e => e.ExerciseId == Bench);
        Assert.Equal([30, 32.5m, 35], bench.WeightsKg); // 45 % of 80 kg, in steps of 2.5
    }

    [Fact]
    public async Task The_draft_starts_from_what_is_lifted_already()
    {
        _db.Log(Start.AddDays(-3), (Curl, [(16, 10)]));
        var draft = await _plans.DraftAsync(_db.Sam.Id, Request(new PlanDayInput(DayOfWeek.Monday, PlanFocus.Arms, [Muscle.Biceps])) with { ExerciseIds = [Curl] }, Ct);
        Assert.Equal([12, 14, 16], draft.Days[0].Exercises[0].WeightsKg);
    }

    [Fact]
    public async Task A_day_without_exercises_is_refused() =>
        await Assert.ThrowsAsync<ValidationException>(() => _plans.DraftAsync(_db.Sam.Id, Request(new PlanDayInput(DayOfWeek.Monday, PlanFocus.Legs, [Muscle.Quads])) with { ExerciseIds = [Curl] }, Ct));

    [Fact]
    public void Two_sessions_on_one_weekday_are_refused()
    {
        var day = On(DayOfWeek.Monday, Ask(Curl, 2, 8));
        Assert.True(new PlanRequestValidator().Validate(Request(day)).IsValid);
        Assert.False(new PlanRequestValidator().Validate(Request(day, day)).IsValid);
        Assert.False(new PlanRequestValidator().Validate(Request(On(DayOfWeek.Monday, Ask(Curl, 2, 8), Ask(Curl, 2, 8)))).IsValid);
        Assert.False(new PlanRequestValidator().Validate(Request(On(DayOfWeek.Monday, Ask(Curl, 2)))).IsValid);
    }

    // ── Starting from what was really lifted ──────────────────────────────

    private async Task<ProgressionDto> Next(Guid id) => (await _progress.GetBoardAsync(_db.Sam.Id, Ct)).Exercises.Single(p => p.ExerciseId == id);

    [Fact]
    public async Task An_estimate_that_was_too_heavy_gives_way_to_what_was_lifted()
    {
        await _plans.CreateAsync(_db.Sam.Id, Request(On(DayOfWeek.Monday, Ask(Hammer, 2, 14, 14, 14))), Ct);
        // Nothing done in the first week: the estimate still stands.
        _db.Today = Start.AddDays(7);
        Assert.Equal([14, 14, 14], await Weights(_db.Today));
        _db.Log(_db.Today, (Hammer, [(6, 10), (6, 10), (6, 10)]));

        var next = await Next(Hammer);
        Assert.Equal((ProgressionStatus.Building, 6m), (next.Status, next.NextWeightKg));
        Assert.StartsWith("Your plan now starts from what you lifted, 6 kg.", next.Reason);
        Assert.Equal([14, 14, 14], await Weights(Start));
        Assert.Equal([6, 6, 6], await Weights(Start.AddDays(14)));
        Assert.Equal([8, 8, 8], await Weights(Start.AddDays(28)));
        Assert.False((await Day(_db.Today)).Exercises[0].Raised);

        await Complete(Start.AddDays(14));
        _db.Today = Start.AddDays(28);
        var day = await Day(_db.Today);
        Assert.Equal([8, 8, 8], day.Exercises[0].Sets.Select(s => s.WeightKg));
        Assert.True(day.Exercises[0].Raised);
    }

    [Fact]
    public async Task A_session_under_way_is_not_taken_for_a_lighter_one()
    {
        await Curls();
        Task Tick(params decimal[] done) => _plans.TickAsync(_db.Sam.Id, Start, new([new(Curl, [.. done.Select(kg => new PlannedSetDto(kg, 10, true))])]), Ct);
        await Tick(8);
        Assert.Equal([8, 10, 12], await Weights(Start));
        await Tick(8, 10);
        Assert.Equal([8, 10, 12], await Weights(Start));
        // The first set done with less: the next ones follow.
        _db.Workouts.Clear();
        await Tick(6);
        Assert.Equal([6, 8, 10], await Weights(Start));
    }

    [Fact]
    public async Task Only_the_first_session_decides_and_more_than_planned_changes_nothing()
    {
        await Curls();
        _db.Log(Start, (Curl, [(8, 10), (10, 10), (14, 10)]));
        _db.Log(Start.AddDays(7), (Curl, [(4, 10), (4, 10), (4, 10)]));
        _db.Today = Start.AddDays(8);
        Assert.Equal([8, 10, 12], await Weights(Start.AddDays(14)));
    }

    [Fact]
    public async Task More_help_from_the_machine_is_less_lifted()
    {
        await _plans.CreateAsync(_db.Sam.Id, Request(On(DayOfWeek.Monday, Ask(Assisted, -5, 30, 30))), Ct);
        _db.Log(Start, (Assisted, [(45, 10), (45, 10)]));
        Assert.Equal([45, 45], await Weights(Start.AddDays(7)));
        Assert.Equal([40, 40], await Weights(Start.AddDays(28)));
    }

    [Fact]
    public void Every_assisted_exercise_progresses_with_less_help()
    {
        var assisted = ExerciseCatalog.All.Where(e => e.NameEn.StartsWith("Assisted")).ToList();
        Assert.Equal(6, assisted.Count);
        Assert.All(assisted, e =>
        {
            Assert.Equal(-e.StepKg, StartingWeights.Step(e, new ProgressionRules(e.RepMin, e.RepMax, e.StepKg, 14, e.Equipment), false));
            Assert.True(StartingWeights.Suggest(e, -e.StepKg, TrainingLevel.Advanced, 80, 10) < StartingWeights.Suggest(e, -e.StepKg, TrainingLevel.Beginner, 80, 10));
        });
    }

    // ── Another session than planned ───────────────────────────────────────

    private static readonly Guid Row = ExerciseCatalog.IdFor("barbell-row"), Press = ExerciseCatalog.IdFor("overhead-press"), Pulldown = ExerciseCatalog.IdFor("lat-pulldown");

    /// <summary>Push on Monday, pull on Wednesday, legs on Friday.</summary>
    private Task<PlanDto> Ppl() => _plans.CreateAsync(_db.Sam.Id, Request(
        new(DayOfWeek.Monday, PlanFocus.Push, [Muscle.Chest, Muscle.Shoulders, Muscle.Triceps], [Ask(Bench, 2.5m, 40, 40)]),
        new(DayOfWeek.Wednesday, PlanFocus.Pull, [Muscle.Back, Muscle.Biceps], [Ask(PullUp, 0, 0, 0), Ask(Curl, 2, 8, 8)]),
        new(DayOfWeek.Friday, PlanFocus.Legs, [Muscle.Quads, Muscle.Hamstrings], [Ask(Squat, 5, 60, 60)])), Ct);

    private Task<PlanMoveDto> Adjust(DateOnly? date = null, PlanFocus? focus = null, bool rest = false) => _plans.AdjustAsync(_db.Sam.Id, date, focus, null, rest, Ct);
    private async Task<string> Week(int week = 0) => string.Join(" ", (await _plans.GetAsync(_db.Sam.Id, Ct))!.Sessions
        .Where(s => s.Date >= Start.AddDays(7 * week) && s.Date < Start.AddDays(7 * week + 7)).Select(s => $"{s.Date.DayOfWeek.ToString()[..3]}:{s.Focus}:{s.Status}"));

    [Fact]
    public async Task Pull_done_on_a_push_day_swaps_the_two_this_week_only()
    {
        await Ppl();
        _db.Log(Start, (PullUp, [(0, 10), (0, 10)]), (Curl, [(8, 10), (8, 10)]));
        var seen = await _plans.CompareAsync(_db.Sam.Id, Start, Ct);
        Assert.Equal((PlanFocus.Push, PlanFocus.Pull, DayOfWeek.Wednesday), (seen!.Planned!.Value, seen.LooksLike, seen.PlanDay));

        var r = await Adjust();
        Assert.True(r.Changed);
        Assert.Null(r.LeftOver);
        Assert.Equal("Monday is Pull now. Push moves to Wednesday.", r.Message);
        Assert.Equal("Mon:Pull:Done Wed:Push:Upcoming Fri:Legs:Upcoming", await Week());
        Assert.Equal("Mon:Push:Upcoming Wed:Pull:Upcoming Fri:Legs:Upcoming", await Week(1));
        Assert.Equal("Bench press", (await Day(Start.AddDays(2))).Exercises.Single().Name);
        Assert.Equal(DayOfWeek.Monday, (await Day(Start.AddDays(2))).PlanDay);

        Assert.Null(await _plans.CompareAsync(_db.Sam.Id, Start, Ct));
        Assert.False((await Adjust()).Changed);
        // And back, without a trace.
        Lang.Use("fr");
        Assert.Equal("Lundi devient Push. Pull passe à mercredi.", (await Adjust(focus: PlanFocus.Push)).Message);
        Lang.Use("en");
        Assert.Equal("Mon:Push:Today Wed:Pull:Upcoming Fri:Legs:Upcoming", await Week());
        Assert.Empty(_db.Plan!.Moves);
    }

    [Fact]
    public async Task Exercises_outside_the_plan_are_recognised_by_their_muscles()
    {
        await Ppl();
        _db.Log(Start, (Row, [(40, 10)]), (Pulldown, [(50, 10)]));
        Assert.Equal(PlanFocus.Pull, (await _plans.CompareAsync(_db.Sam.Id, Start, Ct))!.LooksLike);
        await Adjust();
        var day = await Day(Start);
        Assert.Equal((PlanFocus.Pull, 4), (day.Focus!.Value, day.Exercises.Count));
    }

    [Fact]
    public async Task The_planned_session_and_a_mixed_one_change_nothing()
    {
        await Ppl();
        _db.Log(Start, (Press, [(30, 10)]));
        Assert.Null(await _plans.CompareAsync(_db.Sam.Id, Start, Ct));
        Assert.False((await Adjust()).Changed);
        _db.Workouts.Clear();
        _db.Log(Start, (Bench, [(40, 10)]), (Curl, [(8, 10)]));
        Assert.False((await Adjust()).Changed);
        _db.Workouts.Clear();
        await Assert.ThrowsAsync<ValidationException>(() => Adjust());
        Assert.Empty(_db.Plan!.Moves);
    }

    [Fact]
    public async Task On_a_rest_day_the_session_comes_forward_and_its_day_is_free()
    {
        await Ppl();
        _db.Today = Start.AddDays(1);
        _db.Log(_db.Today, (Squat, [(60, 10), (60, 10)]));
        Assert.Equal("Tuesday is Legs now.", (await Adjust()).Message);
        Assert.Equal("Mon:Push:Missed Tue:Legs:Done Wed:Pull:Upcoming", await Week());
    }

    [Fact]
    public async Task A_missed_session_caught_up_leaves_one_over_that_can_go_on_a_free_day()
    {
        await Ppl();
        _db.Today = Start.AddDays(2);
        _db.Log(_db.Today, (Bench, [(40, 10), (40, 10)]));
        var r = await Adjust();
        Assert.Equal((PlanFocus.Pull, DayOfWeek.Wednesday), (r.LeftOver!.Value, r.LeftOverPlanDay!.Value));
        Assert.Equal([Start.AddDays(3), Start.AddDays(5), Start.AddDays(6)], r.FreeDays);
        Assert.Equal("Wed:Push:Done Fri:Legs:Upcoming", await Week());
        await Adjust(Start.AddDays(5), PlanFocus.Pull);
        Assert.Equal("Wed:Push:Done Fri:Legs:Upcoming Sat:Pull:Upcoming", await Week());
    }

    [Fact]
    public async Task Rest_dates_out_of_reach_and_unknown_sessions()
    {
        await Ppl();
        Assert.Equal(PlanFocus.Legs, (await Adjust(Start.AddDays(4), rest: true)).LeftOver);
        Assert.Equal("Mon:Push:Today Wed:Pull:Upcoming", await Week());
        await Assert.ThrowsAsync<NotFoundException>(() => Adjust(focus: PlanFocus.Arms));
        await Assert.ThrowsAsync<ValidationException>(() => Adjust(Start.AddDays(-1), PlanFocus.Pull));
        _db.Today = Start.AddDays(21);
        await Assert.ThrowsAsync<ValidationException>(() => Adjust(Start.AddDays(11), PlanFocus.Push));
    }

    [Fact]
    public async Task Sessions_that_were_moved_still_earn_their_step()
    {
        await Ppl();
        for (var week = 0; week < 4; week++)
        {
            _db.Today = Start.AddDays(7 * week);
            _db.Log(_db.Today, (PullUp, [(0, 10), (0, 10)]), (Curl, [(8, 10), (8, 10)]));
            await Adjust();
            await Complete(_db.Today.AddDays(2));
        }
        _db.Today = Start.AddDays(28);
        Assert.Equal([42.5m, 42.5m], await Weights(_db.Today));
        Assert.Equal([10, 10], await Weights(_db.Today.AddDays(2), 1));
    }

    [Fact]
    public async Task One_exercise_of_a_day_can_change_and_the_others_stay()
    {
        await Ppl();
        var plan = await _plans.ChangeDayAsync(_db.Sam.Id, DayOfWeek.Wednesday, new(Remove: [new(PullUp)], Put: [new(Row, [50, 50, 50], null), new(Curl, null, 12)]), _ => Task.CompletedTask, Ct);
        Assert.Equal([("Dumbbell curl", 12, 8m), ("Barbell row", 10, 50m)], plan.Days[1].Exercises.Select(e => (e.Name, e.Reps, e.WeightsKg[0])));
        await Assert.ThrowsAsync<NotFoundException>(() => _plans.ChangeDayAsync(_db.Sam.Id, DayOfWeek.Wednesday, new(Remove: [new(Squat)]), _ => Task.CompletedTask, Ct));
    }

    // ── Cardio ─────────────────────────────────────────────────────────────

    private static readonly CardioEffort Walk = new() { Minutes = 15, SpeedKmh = 5, InclinePercent = 4.5m };
    private async Task<CardioEntryDto> Did(DateOnly date, string machine, CardioEffort effort, Guid? planned = null) =>
        await new CardioService(_db, _db, new TrainingContextLoader(_db, _db, _db, _db, _db, _db)).SaveAsync(_db.Sam.Id, Guid.NewGuid(), new(date, machine, effort, null, planned), Ct);

    [Fact]
    public async Task Cardio_stands_among_the_exercises_and_is_ticked_off()
    {
        await _plans.CreateAsync(_db.Sam.Id, Request(On(DayOfWeek.Monday, Ask(Curl, 2, 8, 10, 12), Ask(Bench, 2.5m, 40))), Ct);
        var before = (await _plans.GetAsync(_db.Sam.Id, Ct))!.Days[0];
        PlanExerciseInput[] both = [Ask(Curl, 2, 8, 10, 12), Ask(Bench, 2.5m, 40)];
        var day = (await _plans.SaveDayAsync(_db.Sam.Id, DayOfWeek.Monday, new(both, [new("rowing-machine", new() { Minutes = 10 }, 3), new("treadmill", Walk, 1)]), Ct)).Days[0];
        Assert.Equal([("treadmill", 1, 106), ("rowing-machine", 3, 93)], day.Cardio.Select(c => (c.Machine, c.At, c.Kcal)));
        Assert.Equal((before.Minutes + 25, before.Kcal + 199), (day.Minutes, day.Kcal));

        // An app that knows nothing of cardio leaves it where it is.
        day = (await _plans.SaveDayAsync(_db.Sam.Id, DayOfWeek.Monday, new([.. both.Reverse()]), Ct)).Days[0];
        Assert.Equal([1, 3], day.Cardio.Select(c => c.At));
        Assert.Equal([Bench, Curl], day.Exercises.Select(e => e.ExerciseId));

        await Complete(Start);
        Assert.Equal(SessionStatus.Today, (await Day(Start)).Status);
        await Did(Start, "treadmill", Walk with { Minutes = 20 }, day.Cardio[0].Id);
        // Logged some other way, it takes the place of its machine.
        await Did(Start, "rowing-machine", new() { Minutes = 10 });
        await Did(Start, "elliptical", new() { Minutes = 5 });
        var done = await Day(Start);
        Assert.Equal(SessionStatus.Done, done.Status);
        Assert.Equal([("treadmill", 20m, true, 1), ("rowing-machine", 10m, true, 3), ("elliptical", 5m, false, 4)],
            done.Cardio.Select(c => (c.Machine, c.Effort.Minutes, c.PlanCardioId is not null, c.At)));
        Assert.All(done.Cardio, c => Assert.NotNull(c.EntryId));
    }

    [Fact]
    public async Task Changed_cardio_leaves_past_sessions_alone_and_follows_to_a_new_plan()
    {
        await Curls();
        await _plans.SaveDayAsync(_db.Sam.Id, DayOfWeek.Monday, new([Ask(Curl, 2, 8, 10, 12)], [new("treadmill", Walk, 0)]), Ct);
        await Complete(Start);
        await Did(Start, "treadmill", Walk);
        _db.Today = Start.AddDays(1);
        await _plans.SaveDayAsync(_db.Sam.Id, DayOfWeek.Monday, new([], [new("treadmill", Walk with { Minutes = 30 }, 0)]), Ct);
        Assert.Equal((15m, 1), ((await Day(Start)).Cardio.Single().Effort.Minutes, (await Day(Start)).Exercises.Count));
        var next = await Day(Start.AddDays(7));
        Assert.Equal((30m, 0, SessionStatus.Upcoming), (next.Cardio.Single().Effort.Minutes, next.Exercises.Count, next.Status));

        var plan = await Curls();
        Assert.Equal(30, plan.Days[0].Cardio.Single().Effort.Minutes);
    }

    [Fact]
    public async Task A_day_of_cardio_alone_counts_as_training()
    {
        await Curls();
        await Did(Start, "stair-climber", new() { Minutes = 25 });
        _db.Today = Start.AddDays(2);
        await Did(Start.AddDays(2), "stair-climber", new() { Minutes = 25 });
        var rest = await Day(Start.AddDays(2));
        Assert.Equal((null, SessionStatus.Done, 1), (rest.Focus, rest.Status, rest.Cardio.Count));
        Assert.Equal(2, (await _progress.GetBoardAsync(_db.Sam.Id, Ct)).SessionsThisWeek);
        var stats = await _progress.GetStatsAsync(_db.Sam.Id, 12, Ct);
        Assert.Equal([3, 3], stats.Days.Select(d => d.Sets));
        Assert.Equal(0, stats.TotalWorkouts);
        await Assert.ThrowsAsync<ValidationException>(() => Did(Start.AddDays(3), "treadmill", Walk));
    }

    // ── Finished without all of it ─────────────────────────────────────────

    private Task<PlanCloseDto> Close(DateOnly? date = null, bool reopen = false, params Guid[] exercises) => _plans.CloseAsync(_db.Sam.Id, date, exercises, [], reopen, Ct);

    [Fact]
    public async Task A_day_can_be_closed_without_what_was_skipped_and_opened_again()
    {
        await Ppl();
        _db.Log(Start.AddDays(2), (PullUp, [(0, 10), (0, 10)]));
        // The day after.
        _db.Today = Start.AddDays(3);
        Assert.Equal(SessionStatus.Partial, (await Day(Start.AddDays(2))).Status);

        var closed = await Close(Start.AddDays(2));
        Assert.Equal(("Wednesday: session done. Left out: Dumbbell curl.", SessionStatus.Done), (closed.Message, closed.Status));
        var day = await Day(Start.AddDays(2));
        Assert.Equal((SessionStatus.Done, false, true), (day.Status, day.Exercises[0].Skipped, day.Exercises[1].Skipped));
        Assert.Contains("Wed:Pull:Done", await Week());
        Assert.Contains("Wed:Pull:Upcoming", await Week(1));
        Assert.Single(_db.Workouts.Single().Exercises);
        Assert.Equal(closed.Message, (await Close(Start.AddDays(2))).Message);
        Assert.Single(_db.Plan!.Skips);

        Assert.Equal(["Dumbbell curl"], (await Close(Start.AddDays(2), reopen: true)).StillOpen);
        Assert.Equal(SessionStatus.Partial, (await Day(Start.AddDays(2))).Status);
        Assert.Empty(_db.Plan!.Skips);
    }

    [Fact]
    public async Task Only_what_is_named_is_left_out()
    {
        await _plans.CreateAsync(_db.Sam.Id, Request(On(DayOfWeek.Monday, Ask(Curl, 2, 8), Ask(Hammer, 2, 8), Ask(Bench, 2.5m, 40))), Ct);
        _db.Log(Start, (Curl, [(8, 10)]));
        var r = await Close(null, false, Hammer);
        Assert.Equal((SessionStatus.Today, "Hammer curl", "Bench press"), (r.Status, r.Skipped.Single(), r.StillOpen.Single()));
        // Done after all: that is what counts.
        _db.Log(Start.AddDays(-30));
        await _plans.TickAsync(_db.Sam.Id, Start, new([new(Hammer, [new(8, 10, true)]), new(Bench, [new(40, 10, true)])]), Ct);
        var day = await Day(Start);
        Assert.Equal((SessionStatus.Done, false), (day.Status, day.Exercises[1].Skipped));
        await Assert.ThrowsAsync<NotFoundException>(() => Close(null, false, Squat));
    }

    [Fact]
    public async Task What_was_skipped_does_not_earn_its_step()
    {
        await _plans.CreateAsync(_db.Sam.Id, Request(On(DayOfWeek.Monday, Ask(Curl, 2, 8), Ask(Bench, 2.5m, 40))), Ct);
        for (var week = 0; week < 4; week++)
        {
            _db.Today = Start.AddDays(7 * week);
            _db.Log(_db.Today, (Curl, [(8, 10)]));
            await Close();
        }
        _db.Today = Start.AddDays(28);
        Assert.Equal([10], await Weights(_db.Today));
        Assert.Equal([40], await Weights(_db.Today, 1));
    }

    [Fact]
    public async Task An_empty_a_coming_and_an_old_day_cannot_be_closed()
    {
        await Ppl();
        await Assert.ThrowsAsync<ConflictException>(() => Close());
        await Assert.ThrowsAsync<ValidationException>(() => Close(Start.AddDays(2)));
        _db.Today = Start.AddDays(1);
        await Assert.ThrowsAsync<NotFoundException>(() => Close());
        _db.Log(Start, (Bench, [(40, 10)]));
        _db.Today = Start.AddDays(14);
        await Assert.ThrowsAsync<ValidationException>(() => Close(Start));
    }

    private sealed class PlanDb(DateOnly today) : TimeProvider, IUserRepository, IExerciseRepository, IWorkoutRepository, IPlanRepository, ICardioRepository, IUnitOfWork
    {
        public DateOnly Today { get; set; } = today;
        public User Sam { get; } = new() { Email = "sam@example.com", TimeZone = "UTC" };
        public List<Workout> Workouts { get; } = [];
        public Plan? Plan { get; private set; }
        public override DateTimeOffset GetUtcNow() => new(Today.ToDateTime(new(12, 0)), TimeSpan.Zero);

        public void Log(DateOnly date, params (Guid Id, (decimal Kg, int Reps)[] Sets)[] done) => Workouts.Add(new()
        {
            UserId = Sam.Id, Date = date,
            Exercises = [.. done.Select((d, i) => new WorkoutExercise
            {
                ExerciseId = d.Id, Exercise = ExerciseCatalog.All.Single(e => e.Id == d.Id), Position = i,
                Sets = [.. d.Sets.Select((s, n) => new WorkoutSet { Position = n, WeightKg = s.Kg, Reps = s.Reps })]
            })]
        });

        public void Add(Plan plan) => Plan = plan;
        public void Remove(Plan plan) => Plan = null;
        Task<Plan?> IPlanRepository.GetAsync(Guid userId, CancellationToken ct) => Task.FromResult(Plan);

        Task<User?> IUserRepository.GetAsync(Guid id, CancellationToken ct) => Task.FromResult(id == Sam.Id ? Sam : null);
        public void Add(User user) => throw new NotSupportedException();
        public Task<User?> GetByEmailAsync(string email, CancellationToken ct) => throw new NotSupportedException();
        public Task<bool> EmailExistsAsync(string email, CancellationToken ct) => throw new NotSupportedException();
        public Task<List<User>> ListForRemindersAsync(CancellationToken ct) => throw new NotSupportedException();

        public void Add(Exercise exercise) => throw new NotSupportedException();
        public void Remove(Exercise exercise) => throw new NotSupportedException();
        public Task<bool> IsUsedAsync(Guid exerciseId, CancellationToken ct) => throw new NotSupportedException();
        public Task<ExercisePicture?> GetPictureAsync(Guid exerciseId, CancellationToken ct) => throw new NotSupportedException();
        public void Add(ExercisePicture picture) => throw new NotSupportedException();
        public void Remove(ExercisePicture picture) => throw new NotSupportedException();
        public Task<List<Exercise>> ListVisibleAsync(Guid userId, CancellationToken ct) => Task.FromResult(ExerciseCatalog.All.ToList());
        public Task<List<UserExercise>> ListSettingsAsync(Guid userId, CancellationToken ct) => Task.FromResult(new List<UserExercise>());
        public void Add(UserExercise settings) => throw new NotSupportedException();
        public void Remove(UserExercise settings) => throw new NotSupportedException();

        public void Add(Workout workout) => Workouts.Add(workout);
        public void Remove(Workout workout) => Workouts.Remove(workout);
        Task<Workout?> IWorkoutRepository.GetAsync(Guid userId, DateOnly date, CancellationToken ct) => Task.FromResult(Workouts.FirstOrDefault(w => w.Date == date));
        public Task<List<Workout>> ListAsync(Guid userId, DateOnly from, DateOnly to, CancellationToken ct) => Task.FromResult(Workouts.Where(w => w.Date >= from && w.Date <= to).ToList());
        public Task<Workout?> GetLastAsync(Guid userId, DateOnly until, CancellationToken ct) => Task.FromResult(Workouts.Where(w => w.Date <= until).MaxBy(w => w.Date));
        public Task<List<Workout>> ListContainingAsync(Guid userId, Guid exerciseId, CancellationToken ct) => throw new NotSupportedException();
        public Task<List<HistoryRow>> HistoryAsync(Guid userId, Guid? exerciseId, CancellationToken ct) => Task.FromResult(
            (from w in Workouts from e in w.Exercises from s in e.Sets where exerciseId is null || e.ExerciseId == exerciseId
             select new HistoryRow(e.ExerciseId, w.Date, s.Position, s.WeightKg, s.Reps, s.IsWarmup, s.IsAssumed, s.Rpe)).ToList());

        public List<CardioEntry> CardioDone { get; } = [];
        public void Add(CardioEntry entry) => CardioDone.Add(entry);
        public void Remove(CardioEntry entry) => CardioDone.Remove(entry);
        Task<CardioEntry?> ICardioRepository.GetAsync(Guid id, CancellationToken ct) => Task.FromResult(CardioDone.FirstOrDefault(e => e.Id == id));
        public Task<List<CardioEntry>> ListAsync(Guid userId, CancellationToken ct) => Task.FromResult(CardioDone.Where(e => e.UserId == userId).ToList());

        public Task<int> SaveChangesAsync(CancellationToken ct = default) => Task.FromResult(0);
    }
}
