using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Planning;
using Palier.Domain.Entities;
using Palier.Domain.Enums;

namespace Palier.Tests;

/// <summary>Sessions of a single date, and changes to the days of the fixed week.</summary>
public partial class PlanTests
{
    private static readonly PlanCardioChange Treadmill = new("treadmill", new() { Minutes = 20, SpeedKmh = 5 });

    private Task<PlanEditDto> Edit(DateOnly? date = null, SessionStart start = SessionStart.Current, PlanFocus? focus = null, DayOfWeek? copy = null, PlanEdit? edit = null) =>
        _plans.EditSessionAsync(_db.Sam.Id, date, start, copy, focus, edit ?? new(), _ => Task.CompletedTask, Ct);
    private Task<PlanEditDto> Reset(DateOnly? date = null) => _plans.ResetSessionAsync(_db.Sam.Id, date, Ct);
    private static PlanChange Lift(Guid id, params decimal[] weights) => new(id, weights, null);
    private static string[] Names(PlanDateDto day) => [.. day.Exercises.Where(e => e.Planned).Select(e => e.Name)];

    [Fact]
    public async Task A_tired_leg_day_becomes_cardio_on_that_date_only()
    {
        await Ppl();
        var friday = Start.AddDays(4);
        var r = await Edit(friday, SessionStart.Empty, edit: new(Cardio: [Treadmill]));
        Assert.Equal((PlanFocus.Custom, true, SessionStatus.Upcoming), (r.Session!.Focus!.Value, r.Session.Own, r.Session.Status));
        Assert.Equal([Muscle.Cardio], r.Session.Muscles);
        Assert.Empty(r.Session.Exercises);
        // Legs can still go elsewhere this week.
        Assert.Equal((PlanFocus.Legs, 4), (r.LeftOver, r.FreeDays.Count));
        Assert.Equal("Mon:Push:Today Wed:Pull:Upcoming Fri:Custom:Upcoming", await Week());
        Assert.Equal("Mon:Push:Upcoming Wed:Pull:Upcoming Fri:Legs:Upcoming", await Week(1));
        Assert.Equal(["Squat"], (await _plans.GetAsync(_db.Sam.Id, Ct))!.Days[2].Exercises.Select(e => e.Name));

        _db.Today = friday;
        await Did(friday, "treadmill", Treadmill.Effort);
        Assert.Equal(SessionStatus.Done, (await Day(friday)).Status);

        Assert.Equal("Friday is Legs again, as in the plan.", (await Reset()).Message);
        Assert.Equal(3, _db.Plan!.Days.Count);
        Assert.Empty(_db.Plan.Moves);
        Assert.Single(_db.CardioDone);
        Assert.Equal("This date already follows the plan.", (await Reset()).Message);
    }

    [Fact]
    public async Task What_was_logged_becomes_the_session_and_leaves_nothing_hanging()
    {
        await Ppl();
        _db.Today = Start.AddDays(2);
        _db.Log(_db.Today, (Bench, [(40, 10), (45, 8)]), (Press, [(30, 10)]));
        Assert.Equal(["Pull-up", "Dumbbell curl"], Names(await Day(_db.Today)));

        var r = await Edit(start: SessionStart.Logged);
        Assert.Equal(["Bench press", "Overhead press"], Names(r.Session!));
        Assert.Equal((PlanFocus.Push, SessionStatus.Done, PlanFocus.Pull), (r.Session!.Focus, r.Session.Status, r.LeftOver));
        Assert.Empty(r.StillLogged);
        Assert.Null(await _plans.CompareAsync(_db.Sam.Id, _db.Today, Ct));
        // Pull is done on Saturday instead, and comes back as usual next week.
        await Adjust(Start.AddDays(5), PlanFocus.Pull);
        Assert.Equal("Mon:Push:Missed Wed:Push:Done Fri:Legs:Upcoming Sat:Pull:Upcoming", await Week());
        Assert.Contains("Wed:Pull:Upcoming", await Week(1));
        await Assert.ThrowsAsync<ValidationException>(() => Edit(Start, SessionStart.Logged));
    }

    [Fact]
    public async Task Exercises_are_swapped_taken_out_added_and_ordered_and_logged_sets_stay()
    {
        await Ppl();
        _db.Today = Start.AddDays(2);
        _db.Log(_db.Today, (Curl, [(8, 10), (8, 10)]));
        var r = await Edit(edit: new([new(new(PullUp), Lift(Row, 50, 50))], [new(Curl)], [Lift(Pulldown, 40)], [Treadmill], [new(null, "treadmill"), new(Pulldown)]));
        Assert.Equal(["Lat pulldown", "Barbell row"], Names(r.Session!));
        Assert.Equal((0, PlanFocus.Pull), (r.Session!.Cardio.Single().At, r.Session.Focus!.Value));
        Assert.Equal("Dumbbell curl", r.StillLogged.Single());
        Assert.Null(r.LeftOver);
        Assert.Equal(2, _db.Workouts.Single().Exercises.Single().Sets.Count);

        // Changed again, there is still one session for that date.
        await Edit(edit: new(Put: [new(Row, null, 6)]));
        Assert.Equal(4, _db.Plan!.Days.Count);
        Assert.Equal([6, 6], (await Day(_db.Today)).Exercises[1].Sets.Select(s => s.Reps));
        await Assert.ThrowsAsync<ConflictException>(() => Edit(edit: new([new(new(Row), Lift(Pulldown))])));
        await Assert.ThrowsAsync<NotFoundException>(() => Edit(edit: new(Remove: [new(Squat)])));
        await Assert.ThrowsAsync<ValidationException>(() => Edit(Start.AddDays(-20), edit: new(Remove: [new(Row)])));
    }

    [Fact]
    public async Task A_session_of_one_date_can_be_a_copy_be_ticked_and_be_moved()
    {
        await Ppl();
        var copy = await Edit(Start.AddDays(1), copy: DayOfWeek.Friday);
        Assert.Equal((PlanFocus.Legs, "Squat"), (copy.Session!.Focus!.Value, Names(copy.Session).Single()));
        Assert.Equal("Mon:Push:Today Tue:Legs:Upcoming Wed:Pull:Upcoming Fri:Legs:Upcoming", await Week());
        Assert.Equal(SessionStatus.Done, (await Complete(Start.AddDays(1))).Status);

        // Pull without curls goes with its change to Thursday, and Wednesday is free.
        await Edit(Start.AddDays(2), edit: new(Remove: [new(Curl)]));
        await Adjust(Start.AddDays(3), PlanFocus.Pull);
        Assert.Equal(["Pull-up"], Names(await Day(Start.AddDays(3))));
        Assert.Equal("Mon:Push:Missed Tue:Legs:Done Thu:Pull:Upcoming Fri:Legs:Upcoming", await Week());
        await Adjust(Start.AddDays(3), rest: true);
        Assert.Equal(4, _db.Plan!.Days.Count);
    }

    [Fact]
    public async Task Weights_of_one_date_do_not_change_those_of_the_plan()
    {
        await Curls();
        for (var week = 0; week < 4; week++)
        {
            if (week == 1) await Edit(Start.AddDays(7), edit: new(Put: [Lift(Curl, 4, 4)]));
            await Complete(Start.AddDays(7 * week));
        }
        Assert.Equal([4, 4], await Weights(Start.AddDays(7)));
        _db.Today = Start.AddDays(28);
        Assert.Equal([10, 12, 14], await Weights(_db.Today));
    }

    [Fact]
    public async Task Part_of_a_mixed_day_is_still_that_day_and_cardio_is_not()
    {
        await _plans.CreateAsync(_db.Sam.Id, Request(new PlanDayInput(DayOfWeek.Monday, PlanFocus.Custom, [Muscle.Chest, Muscle.Back], [Ask(Bench, 2.5m, 40), Ask(Row, 2.5m, 40)])), Ct);
        var part = await Edit(edit: new(Remove: [new(Row)]));
        Assert.Equal((null, PlanFocus.Custom, Muscle.Chest), (part.LeftOver, part.Session!.Focus!.Value, part.Session.Muscles.Single()));
        Assert.Equal(PlanFocus.Custom, (await Edit(start: SessionStart.Empty, edit: new(Cardio: [Treadmill]))).LeftOver);
    }

    [Fact]
    public async Task What_was_closed_stays_closed_after_a_change()
    {
        await Ppl();
        _db.Today = Start.AddDays(2);
        _db.Log(_db.Today, (PullUp, [(0, 10), (0, 10)]));
        await Close();
        await Edit(edit: new(Order: [new(Curl)]));
        Assert.Equal(SessionStatus.Done, (await Day(_db.Today)).Status);
        await Edit(edit: new(Remove: [new(Curl)]));
        Assert.Empty(_db.Plan!.Skips);
    }

    [Fact]
    public async Task Undoing_a_swap_puts_both_sessions_back()
    {
        await Ppl();
        await Adjust(focus: PlanFocus.Pull);
        Assert.StartsWith("Mon:Pull:Today Wed:Push", await Week());
        await Reset();
        Assert.StartsWith("Mon:Push:Today Wed:Pull", await Week());
        Assert.Empty(_db.Plan!.Moves);
    }

    // ── The fixed week ─────────────────────────────────────────────────────

    [Fact]
    public async Task A_day_is_added_and_taken_out_without_rewriting_the_past()
    {
        await Ppl();
        _db.Today = Start.AddDays(9);
        var plan = await _plans.AddDayAsync(_db.Sam.Id, new(DayOfWeek.Tuesday, PlanFocus.Arms, [Muscle.Biceps, Muscle.Triceps]), Ct);
        Assert.Equal((4, 4), (plan.Days.Count, _db.Sam.WeeklySessionsGoal));
        // Nobody said which exercises: what the plan has for these muscles.
        Assert.Equal("Dumbbell curl", plan.Days[1].Exercises.Single().Name);
        Assert.DoesNotContain("Tue", await Week() + await Week(1));
        Assert.Contains("Tue:Arms", await Week(2));
        await Assert.ThrowsAsync<ConflictException>(() => _plans.AddDayAsync(_db.Sam.Id, new(DayOfWeek.Tuesday, PlanFocus.Arms, [Muscle.Biceps]), Ct));

        await _plans.RemoveDayAsync(_db.Sam.Id, DayOfWeek.Wednesday, Ct);
        Assert.Contains("Wed:Pull:Missed", await Week());
        Assert.DoesNotContain("Wed", await Week(1) + await Week(2));
        // The same weekday again.
        await _plans.AddDayAsync(_db.Sam.Id, new(DayOfWeek.Wednesday, PlanFocus.Legs, [Muscle.Quads], ExerciseIds: [Squat]), Ct);
        Assert.Contains("Wed:Pull:Missed", await Week());
        Assert.Contains("Wed:Legs:Today", await Week(1));
    }

    [Fact]
    public async Task The_last_day_stays_and_a_removed_one_leaves_rest_where_it_was_moved()
    {
        await Ppl();
        await Adjust(focus: PlanFocus.Pull);
        await _plans.RemoveDayAsync(_db.Sam.Id, DayOfWeek.Wednesday, Ct);
        Assert.Equal("Wed:Push:Upcoming Fri:Legs:Upcoming", await Week());
        await _plans.RemoveDayAsync(_db.Sam.Id, DayOfWeek.Friday, Ct);
        await Assert.ThrowsAsync<ConflictException>(() => _plans.RemoveDayAsync(_db.Sam.Id, DayOfWeek.Monday, Ct));
    }

    [Fact]
    public async Task A_day_moves_this_week_unless_that_repeats_or_loses_a_session()
    {
        await Ppl();
        _db.Today = Start.AddDays(1);
        await _plans.MoveDayAsync(_db.Sam.Id, DayOfWeek.Friday, DayOfWeek.Saturday, Ct);
        Assert.Equal("Mon:Push:Missed Wed:Pull:Upcoming Sat:Legs:Upcoming", await Week());
        // Monday is over this week: from the next one.
        await _plans.MoveDayAsync(_db.Sam.Id, DayOfWeek.Wednesday, DayOfWeek.Monday, Ct);
        Assert.Equal("Mon:Push:Missed Wed:Pull:Upcoming Sat:Legs:Upcoming", await Week());
        Assert.Equal("Mon:Pull:Upcoming Wed:Push:Upcoming Sat:Legs:Upcoming", await Week(1));
        // On top of a change still to come.
        await _plans.MoveDayAsync(_db.Sam.Id, DayOfWeek.Monday, DayOfWeek.Thursday, Ct);
        Assert.Equal("Mon:Push:Missed Wed:Pull:Upcoming Sat:Legs:Upcoming", await Week());
        Assert.Equal("Wed:Push:Upcoming Thu:Pull:Upcoming Sat:Legs:Upcoming", await Week(1));
        Assert.Equal(3, (await _plans.GetAsync(_db.Sam.Id, Ct))!.Days.Count);
    }

    [Fact]
    public async Task A_moved_day_keeps_what_was_earned()
    {
        await Curls();
        for (var week = 0; week < 3; week++) await Complete(Start.AddDays(7 * week));
        await _plans.MoveDayAsync(_db.Sam.Id, DayOfWeek.Monday, DayOfWeek.Tuesday, Ct);
        Assert.Equal("Mon:Custom:Done", await Week(2));
        Assert.Equal("Tue:Custom:Upcoming", await Week(3));
        await Complete(Start.AddDays(22));
        _db.Today = Start.AddDays(29);
        Assert.Equal([10, 12, 14], await Weights(_db.Today));
    }

    [Fact]
    public async Task Settings_change_and_the_weights_of_today_stay()
    {
        await Curls();
        for (var week = 0; week < 5; week++) await Complete(Start.AddDays(7 * week));
        _db.Today = Start.AddDays(35);
        Assert.Equal([10, 12, 14], await Weights(_db.Today));
        var plan = await _plans.UpdateAsync(_db.Sam.Id, new(Weeks: 20, StepWeeks: 2, RestSeconds: 60, BodyWeightKg: 75), Ct);
        Assert.Equal((20, 2, 60, 75m, 20), (plan.Weeks, plan.StepWeeks, plan.RestSeconds, plan.BodyWeightKg, plan.Sessions.Count));
        Assert.Equal([10, 12, 14], await Weights(_db.Today));
        Assert.Equal([8, 10, 12], await Weights(Start));
        await Assert.ThrowsAsync<ValidationException>(() => _plans.UpdateAsync(_db.Sam.Id, new(Weeks: 5), Ct));
    }
}
