using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Planning;
using Palier.Domain.Entities;
using Palier.Domain.Enums;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

/// <summary>The training plan: made from the onboarding, read by day, changed by weekday, and ticked off into ordinary workouts.</summary>
public sealed class PlanService(IPlanRepository plans, IWorkoutRepository workouts, IUnitOfWork unitOfWork, TrainingContextLoader loader)
{
    private const int MaxRangeDays = 62;

    // ── Making one ─────────────────────────────────────────────────────────

    public async Task<PlanDraftDto> DraftAsync(Guid userId, PlanRequest request, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var plan = Build(context, request);
        // Nothing of this plan has been done yet, whatever the history says.
        var schedule = new PlanSchedule(plan, plan.StartsOn, _ => []);
        return new([.. Ordered(plan).Select(d => ToDto(schedule, d, plan.StartsOn))], schedule.Sessions().Count(), plan.StartsOn, schedule.EndsOn);
    }

    /// <summary>Takes the place of the plan before. Workouts already done stay in the journal.</summary>
    public async Task<PlanDto> CreateAsync(Guid userId, PlanRequest request, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var plan = Build(context, request);
        if (context.Schedule is { } old) plans.Remove(old.Plan);
        plans.Add(plan);
        context.User.WeeklySessionsGoal = plan.Days.Count;
        await unitOfWork.SaveChangesAsync(ct);
        return ToDto(await loader.LoadAsync(userId, ct));
    }

    public async Task DeleteAsync(Guid userId, CancellationToken ct)
    {
        if (await plans.GetAsync(userId, ct) is not { } plan) return;
        plans.Remove(plan);
        await unitOfWork.SaveChangesAsync(ct);
    }

    private static Plan Build(TrainingContext context, PlanRequest r)
    {
        var startsOn = r.StartsOn ?? context.Today;
        if (startsOn < context.Today || startsOn > context.Today.AddDays(31))
            throw new ValidationException("startsOn", T("Start today or within a month.", "Commencez aujourd'hui ou d'ici un mois."));

        var plan = new Plan
        {
            UserId = context.User.Id, Routine = r.Routine, StartsOn = startsOn, Weeks = r.Weeks, StepWeeks = r.StepWeeks,
            Sets = r.Sets, Reps = r.Reps, RestSeconds = r.RestSeconds, RepPauseSeconds = r.RepPauseSeconds, Ramp = r.Ramp,
            Level = r.Level, BodyWeightKg = r.BodyWeightKg
        };
        var chosen = (r.ExerciseIds ?? []).Distinct().Select(context.Require).ToList();
        var shared = PlanBuilder.Share([.. r.Days.Select(d => d.Muscles.ToArray())], chosen, r.Sets);
        foreach (var (input, exercises) in r.Days.Zip(shared))
        {
            var day = new PlanDay { PlanId = plan.Id, Plan = plan, Weekday = input.Weekday, Focus = input.Focus, Muscles = [.. input.Muscles.Distinct()] };
            plan.Days.Add(day);
            if (input.Exercises is { Count: > 0 } given)
                foreach (var e in given) Add(day, context.Require(e.ExerciseId), e, startsOn);
            else
                foreach (var e in exercises) Add(day, e, Propose(context, plan, e), startsOn);
            if (day.Exercises.Count == 0)
                throw new ValidationException("exerciseIds", T("One of your days has no exercise. Choose at least one for its muscles.",
                    "Un de vos jours n'a aucun exercice. Choisissez-en au moins un pour ses muscles."));
        }
        return plan;
    }

    /// <summary>Starts from what the user lifts now, or else from a careful guess.</summary>
    private static PlanExerciseInput Propose(TrainingContext context, Plan plan, Exercise e)
    {
        var step = StartingWeights.Step(e, context.Rules(e), context.Settings(e.Id)?.StepKg is not null);
        if (context.Schedule is { } old && old.Find(e.Id, context.Today) is { } current)
        {
            var now = old.Target(current, context.Today);
            var same = old.Plan.Sets == plan.Sets && old.Plan.Ramp == plan.Ramp;
            var working = current.StepKg < 0 ? now.WeightsKg.Min() : now.WeightsKg.Max();
            return new(e.Id, same ? now.WeightsKg : StartingWeights.Sets(e, working, current.StepKg, plan.Sets, plan.Ramp), plan.Reps, current.StepKg);
        }
        var last = context.Sessions(e.Id).LastOrDefault()?.TopWeightKg ?? 0;
        var top = last > 0 ? last : StartingWeights.Suggest(e, step, plan.Level, plan.BodyWeightKg, plan.Reps);
        return new(e.Id, StartingWeights.Sets(e, top, step, plan.Sets, plan.Ramp), plan.Reps, step);
    }

    private static PlanExercise Add(PlanDay day, Exercise exercise, PlanExerciseInput input, DateOnly from, int? position = null)
    {
        var added = new PlanExercise
        {
            PlanDayId = day.Id, PlanDay = day, ExerciseId = exercise.Id, Exercise = exercise, Position = position ?? day.Exercises.Count,
            WeightsKg = [.. input.WeightsKg], Reps = input.Reps, StepKg = input.StepKg, From = from
        };
        day.Exercises.Add(added);
        return added;
    }

    // ── Reading it ─────────────────────────────────────────────────────────

    public async Task<PlanDto?> GetAsync(Guid userId, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        return context.Schedule is null ? null : ToDto(context);
    }

    /// <summary>Every date of the range with a session, a workout, or both.</summary>
    public async Task<IReadOnlyList<PlanDateDto>> ListDatesAsync(Guid userId, DateOnly from, DateOnly to, CancellationToken ct)
    {
        if (to < from || to.DayNumber - from.DayNumber >= MaxRangeDays)
            throw new ValidationException("to", T($"Choose a period of at most {MaxRangeDays} days.", $"Choisissez une période de {MaxRangeDays} jours maximum."));
        var context = await loader.LoadAsync(userId, ct);
        if (context.Schedule is not { } schedule) return [];

        var done = (await workouts.ListAsync(userId, from, to, ct)).ToDictionary(w => w.Date);
        return [.. Enumerable.Range(0, to.DayNumber - from.DayNumber + 1).Select(from.AddDays)
            .Where(d => done.ContainsKey(d) || schedule.DayOn(d) is not null)
            .Select(d => ToDto(context, schedule, d, done.GetValueOrDefault(d)))];
    }

    // ── Ticking off ────────────────────────────────────────────────────────

    /// <summary>
    /// Writes the ticked sets into the workout of that day, and takes the others out. Sending the same thing twice changes nothing.
    /// </summary>
    public async Task<PlanDateDto> TickAsync(Guid userId, DateOnly date, TickRequest request, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        if (date > context.Today) throw new ValidationException("date", T("This session is still to come.", "Cette séance est encore à venir."));

        var day = schedule.DayOn(date);
        var workout = await workouts.GetAsync(userId, date, ct);
        var isNew = workout is null;
        workout ??= new Workout { UserId = userId, Date = date };
        foreach (var tick in request.Exercises)
        {
            var planned = day is null ? null : PlanSchedule.Exercises(day, date).FirstOrDefault(e => e.ExerciseId == tick.ExerciseId);
            var entry = workout.Exercises.FirstOrDefault(e => e.ExerciseId == tick.ExerciseId);
            if (planned is null && entry is null)
                throw new NotFoundException(T("This exercise is not in that session.", "Cet exercice n'est pas dans cette séance."));
            if (entry is null)
                workout.Exercises.Add(entry = new WorkoutExercise
                {
                    WorkoutId = workout.Id, ExerciseId = tick.ExerciseId, Exercise = context.Require(tick.ExerciseId), Position = workout.Exercises.Count
                });

            var rows = Match(entry.Sets, planned?.WeightsKg.Length ?? 0);
            for (var i = 0; i < tick.Sets.Count; i++)
            {
                var (wanted, logged) = (tick.Sets[i], i < rows.Count ? rows[i] : null);
                if (!wanted.Done)
                {
                    if (logged is not null) entry.Sets.Remove(logged);
                    if (i < rows.Count) rows[i] = null;
                    continue;
                }
                if (logged is null)
                {
                    entry.Sets.Add(logged = new WorkoutSet { WorkoutExerciseId = entry.Id });
                    if (i < rows.Count) rows[i] = logged;
                    else rows.Add(logged);
                }
                else if (logged.WeightKg != wanted.WeightKg || logged.Reps != wanted.Reps) logged.IsAssumed = false;
                (logged.WeightKg, logged.Reps) = (wanted.WeightKg, wanted.Reps);
                logged.PlanSet = i < (planned?.WeightsKg.Length ?? 0) ? i : null;
            }
            foreach (var (i, set) in entry.Sets.Where(s => s.IsWarmup).OrderBy(s => s.Position).Concat(rows.OfType<WorkoutSet>()).Index()) set.Position = i;
            if (entry.Sets.Count == 0) workout.Exercises.Remove(entry);
        }

        if (workout.Exercises.Count == 0)
        {
            if (!isNew) workouts.Remove(workout);
        }
        else if (isNew) workouts.Add(workout);
        else workout.UpdatedAt = DateTime.UtcNow;
        await unitOfWork.SaveChangesAsync(ct);
        return ToDto(context, schedule, date, workout);
    }

    /// <summary>
    /// The logged set for each set of the plan, then those beyond it. A workout told to Claude or typed in carries no ticks:
    /// its sets take the free places in order.
    /// </summary>
    public static List<WorkoutSet?> Match(IEnumerable<WorkoutSet> logged, int planned)
    {
        var rows = new List<WorkoutSet?>(new WorkoutSet?[planned]);
        var loose = new Queue<WorkoutSet>();
        foreach (var s in logged.Where(s => !s.IsWarmup).OrderBy(s => s.Position))
            if (s.PlanSet is { } i && i >= 0 && i < planned && rows[i] is null) rows[i] = s;
            else loose.Enqueue(s);
        for (var i = 0; i < planned && loose.Count > 0; i++) rows[i] ??= loose.Dequeue();
        rows.AddRange(loose);
        return rows;
    }

    // ── Changing a weekday ─────────────────────────────────────────────────

    /// <summary>
    /// Replaces the exercises of a weekday from its next session on. New weights follow the exercise to the other days it is on.
    /// Sessions already done keep what they had.
    /// </summary>
    public async Task<PlanDto> SaveDayAsync(Guid userId, DayOfWeek weekday, SavePlanDayRequest request, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        var day = schedule.Plan.Days.FirstOrDefault(d => d.Weekday == weekday)
                  ?? throw new NotFoundException(T("There is no session on that day.", "Il n'y a pas de séance ce jour-là."));
        var shownOn = NextOn(context, schedule, day)
                      ?? throw new ConflictException(T("This plan is over. Make a new one.", "Ce planning est terminé. Créez-en un nouveau."));
        // The weights on screen are those of the next session, which may be in the next period.
        var from = Max(IsDone(context, schedule, context.Today) ? context.Today.AddDays(1) : context.Today,
            schedule.Period(shownOn) > schedule.Period(context.Today) ? schedule.PeriodStart(schedule.Period(shownOn)) : schedule.Plan.StartsOn);

        var before = PlanSchedule.Exercises(day, shownOn);
        foreach (var gone in before.Where(b => request.Exercises.All(e => e.ExerciseId != b.ExerciseId))) Close(day, gone, from);
        foreach (var (position, input) in request.Exercises.Index())
        {
            var exercise = context.Require(input.ExerciseId);
            if (before.FirstOrDefault(b => b.ExerciseId == input.ExerciseId) is { } same && IsSame(schedule, same, shownOn, input)) same.Position = position;
            else
            {
                if (before.FirstOrDefault(b => b.ExerciseId == input.ExerciseId) is { } old) Close(day, old, from);
                Add(day, exercise, input, from, position);
            }
            foreach (var other in schedule.Plan.Days.Where(d => d != day))
                foreach (var twin in PlanSchedule.Exercises(other, from).Where(e => e.ExerciseId == input.ExerciseId && !IsSame(schedule, e, shownOn, input)))
                {
                    Close(other, twin, from);
                    Add(other, exercise, input, from, twin.Position);
                }
        }
        await unitOfWork.SaveChangesAsync(ct);
        return ToDto(await loader.LoadAsync(userId, ct));
    }

    private static bool IsSame(PlanSchedule schedule, PlanExercise e, DateOnly on, PlanExerciseInput input)
    {
        var now = schedule.Target(e, on);
        return now.WeightsKg.SequenceEqual(input.WeightsKg) && now.Reps == input.Reps && e.StepKg == input.StepKg;
    }

    private static void Close(PlanDay day, PlanExercise e, DateOnly from)
    {
        if (e.From >= from) day.Exercises.Remove(e);
        else e.Until = from;
    }

    // ── Helpers ────────────────────────────────────────────────────────────

    private static PlanSchedule Require(TrainingContext context) =>
        context.Schedule ?? throw new NotFoundException(T("You have no plan yet.", "Vous n'avez pas encore de planning."));

    private static DateOnly Max(DateOnly a, DateOnly b) => a > b ? a : b;

    private static IEnumerable<PlanDay> Ordered(Plan plan) => plan.Days.OrderBy(d => ((int)d.Weekday + 6) % 7);

    /// <summary>The next session of a weekday that is not already done; null when there is none left.</summary>
    private static DateOnly? NextOn(TrainingContext context, PlanSchedule schedule, PlanDay day)
    {
        var from = Max(context.Today, schedule.Plan.StartsOn);
        var date = from.AddDays(((int)day.Weekday - (int)from.DayOfWeek + 7) % 7);
        if (date == context.Today && IsDone(context, schedule, date)) date = date.AddDays(7);
        return date > schedule.EndsOn ? null : date;
    }

    private static bool IsDone(TrainingContext context, PlanSchedule schedule, DateOnly date) => Status(context, schedule, date) == SessionStatus.Done;

    private static SessionStatus Status(TrainingContext context, PlanSchedule schedule, DateOnly date)
    {
        if (date > context.Today) return SessionStatus.Upcoming;
        var any = false;
        var all = true;
        foreach (var e in schedule.DayOn(date) is { } day ? PlanSchedule.Exercises(day, date) : [])
        {
            var done = context.SetsDone(e.ExerciseId, date);
            any |= done > 0;
            all &= done >= e.WeightsKg.Length;
        }
        return Status(context.Today, date, any, all);
    }

    private static SessionStatus Status(DateOnly today, DateOnly date, bool any, bool all) =>
        any && all ? SessionStatus.Done : date == today ? SessionStatus.Today : date > today ? SessionStatus.Upcoming : any ? SessionStatus.Partial : SessionStatus.Missed;

    private static PlanDto ToDto(TrainingContext context)
    {
        var schedule = context.Schedule!;
        var (plan, today) = (schedule.Plan, context.Today);
        var sessions = schedule.Sessions().Select(s => new PlanSessionDto(s.Date, s.Day.Focus, Status(context, schedule, s.Date))).ToList();
        var nextStep = today < plan.StartsOn ? 1 : schedule.Period(today) + 1;
        return new(plan.Routine, plan.StartsOn, schedule.EndsOn, plan.Weeks, plan.StepWeeks, plan.Sets, plan.Reps, plan.RestSeconds, plan.RepPauseSeconds,
            plan.Ramp, plan.Level, plan.BodyWeightKg, today,
            today < plan.StartsOn ? 0 : Math.Min(plan.Weeks, schedule.Week(today) + 1),
            sessions.Count(s => s.Status == SessionStatus.Done), sessions.Count(s => s.Status == SessionStatus.Missed),
            (int)Math.Round(Burned(context, schedule)),
            nextStep < schedule.Periods ? schedule.PeriodStart(nextStep) : null,
            [.. Ordered(plan).Select(d => ToDto(schedule, d, NextOn(context, schedule, d) ?? schedule.EndsOn))], sessions);
    }

    private static PlanWeekdayDto ToDto(PlanSchedule schedule, PlanDay day, DateOnly on)
    {
        var plan = schedule.Plan;
        var (kcal, seconds) = (0m, 0);
        var exercises = PlanSchedule.Exercises(day, on).Select(e =>
        {
            var (now, final) = (schedule.Target(e, on), schedule.TargetIn(e, schedule.Periods - 1));
            var burned = Effort.KcalPerSet(plan, e.Exercise!, now.Reps) * now.WeightsKg.Count;
            kcal += burned;
            seconds += Effort.SecondsPerSet(plan, now.Reps) * now.WeightsKg.Count;
            return new PlanExerciseDto(e.ExerciseId, e.Exercise!.Name(Current), e.Exercise.Muscle, e.Exercise.Equipment,
                now.WeightsKg, now.Reps, e.StepKg, final.WeightsKg, final.Reps, burned);
        }).ToList();
        return new(day.Weekday, day.Focus, day.Muscles, (int)Math.Round(seconds / 60m), (int)Math.Round(kcal), exercises);
    }

    /// <summary>Everything lifted since the plan began, asked for or not.</summary>
    private static decimal Burned(TrainingContext context, PlanSchedule schedule) =>
        context.TrainedExerciseIds.Select(context.Find).OfType<Exercise>().Sum(exercise => context.Sessions(exercise.Id)
            .Where(s => s.Date >= schedule.Plan.StartsOn)
            .Sum(s => s.Sets.Count * Effort.KcalPerSet(schedule.Plan, exercise, RepsOn(schedule, exercise.Id, s.Date) ?? (int)Math.Round(s.Sets.Average(x => x.Reps)))));

    private static int? RepsOn(PlanSchedule schedule, Guid exerciseId, DateOnly date) =>
        schedule.DayOn(date) is { } day && PlanSchedule.Exercises(day, date).FirstOrDefault(e => e.ExerciseId == exerciseId) is { } planned
            ? schedule.Target(planned, date).Reps : null;

    private static PlanDateDto ToDto(TrainingContext context, PlanSchedule schedule, DateOnly date, Workout? workout)
    {
        var plan = schedule.Plan;
        var day = schedule.DayOn(date);
        var asked = day is null ? [] : PlanSchedule.Exercises(day, date);
        var (any, all) = (false, asked.Count > 0);
        var list = asked.Select(e =>
        {
            var target = schedule.Target(e, date);
            var rows = Match(workout?.Exercises.FirstOrDefault(x => x.ExerciseId == e.ExerciseId)?.Sets ?? [], target.WeightsKg.Count);
            any |= rows.Any(r => r is not null);
            all &= rows.All(r => r is not null);
            return Exercise(e.Exercise!, true, target.Reps, e.StepKg, schedule.IsRaised(e, date),
                [.. rows.Select((r, i) => r is null ? new PlannedSetDto(target.WeightsKg[i], target.Reps, false) : new(r.WeightKg, r.Reps, true))]);
        }).ToList();

        foreach (var extra in (workout?.Exercises ?? []).Where(x => asked.All(e => e.ExerciseId != x.ExerciseId)).OrderBy(x => x.Position))
        {
            var sets = Match(extra.Sets, 0);
            if (sets.Count == 0) continue;
            var exercise = extra.Exercise!;
            list.Add(Exercise(exercise, false, (int)Math.Round(sets.Average(s => s!.Reps)), context.Rules(exercise).StepKg, false,
                [.. sets.Select(s => new PlannedSetDto(s!.WeightKg, s.Reps, true))]));
        }

        var status = asked.Count == 0 ? SessionStatus.Done : Status(context.Today, date, any, all);
        return new(date, day?.Focus, day?.Muscles ?? [], Math.Max(0, schedule.Week(date) + 1), status, list);

        PlannedExerciseDto Exercise(Exercise e, bool planned, int reps, decimal step, bool raised, IReadOnlyList<PlannedSetDto> sets) =>
            new(e.Id, e.Name(Current), e.Muscle, e.Equipment, planned, sets, raised, step,
                Effort.KcalPerSet(plan, e, reps), Effort.SecondsPerSet(plan, reps), context.Settings(e.Id)?.Note);
    }
}
