using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Planning;
using Palier.Domain.Entities;
using Palier.Domain.Enums;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

/// <summary>The training plan: made from the onboarding, read by day, changed by weekday, and ticked off into ordinary workouts.</summary>
public sealed partial class PlanService(IPlanRepository plans, IWorkoutRepository workouts, IUnitOfWork unitOfWork, TrainingContextLoader loader)
{
    private const int MaxRangeDays = 62;

    // ── Making one ─────────────────────────────────────────────────────────

    public async Task<PlanDraftDto> DraftAsync(Guid userId, PlanRequest request, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var plan = Build(context, request);
        // Nothing of this plan has been done yet, whatever the history says.
        var schedule = new PlanSchedule(plan, plan.StartsOn, _ => []);
        return new([.. Ordered(schedule).Select(d => ToDto(schedule, d, plan.StartsOn))], schedule.Sessions().Count(), plan.StartsOn, schedule.EndsOn);
    }

    /// <summary>Takes the place of the plan before. Workouts already done stay in the journal.</summary>
    public async Task<PlanDto> CreateAsync(Guid userId, PlanRequest request, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var plan = Build(context, request);
        if (context.Schedule is { } old)
        {
            // The questions are about lifting: the cardio of a weekday stays on it.
            foreach (var day in plan.Days.Where(d => request.Days.All(r => r.Weekday != d.Weekday || r.Cardio is null)))
                if (old.Weekdays.FirstOrDefault(d => d.Weekday == day.Weekday) is { } before)
                    foreach (var c in PlanSchedule.Cardio(before, context.Today)) Add(day, c.Machine, c.Effort, plan.StartsOn, c.Position);
            plans.Remove(old.Plan);
        }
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
        var chosen = r.ExerciseIds is { } ids ? ids.Distinct().Select(context.Require).ToList() : Usual(context);
        var shared = PlanBuilder.Share([.. r.Days.Select(d => d.Muscles.ToArray())], chosen, r.Sets);
        foreach (var (input, exercises) in r.Days.Zip(shared))
        {
            var day = new PlanDay { PlanId = plan.Id, Plan = plan, Weekday = input.Weekday, Focus = input.Focus, Muscles = [.. input.Muscles.Distinct()] };
            plan.Days.Add(day);
            Fill(context, plan, day, input, exercises, startsOn);
            if (day.Exercises.Count + day.Cardio.Count == 0)
                throw new ValidationException("exerciseIds", T("One of your days has no exercise. Choose at least one for its muscles.",
                    "Un de vos jours n'a aucun exercice. Choisissez-en au moins un pour ses muscles."));
        }
        return plan;
    }

    private static void Fill(TrainingContext context, Plan plan, PlanDay day, PlanDayInput input, IEnumerable<Exercise> otherwise, DateOnly from)
    {
        IEnumerable<PlanExerciseInput> exercises = input.Exercises is { Count: > 0 } given ? given
            : (input.ExerciseIds?.Distinct().Select(context.Require) ?? otherwise).Select(e => Propose(context, plan, e));
        Put(context, day, Sequence([.. exercises], input.Cardio ?? []), from);
    }

    /// <summary>What to choose from when nobody said: the plan so far, then what was trained most.</summary>
    private static List<Exercise> Usual(TrainingContext context) =>
        [.. (context.Schedule?.Weekdays.SelectMany(d => PlanSchedule.Exercises(d, Max(context.Today, d.From ?? context.Today))).Select(e => e.ExerciseId) ?? [])
            .Concat(context.TrainedExerciseIds.OrderByDescending(id => context.Sessions(id).Count)).Distinct().Select(context.Find).OfType<Exercise>()];

    /// <summary>Starts from what the user lifts now, or else from a careful guess.</summary>
    private static PlanExerciseInput Propose(TrainingContext context, Plan plan, Exercise e, DateOnly? on = null)
    {
        var step = StartingWeights.Step(e, context.Rules(e), context.Settings(e.Id)?.StepKg is not null);
        if (context.Schedule is { } old && old.Find(e.Id, context.Today) is { } current)
        {
            var now = old.Target(current, on ?? context.Today);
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

    private static void Add(PlanDay day, string machine, CardioEffort effort, DateOnly from, int position) =>
        day.Cardio.Add(new() { PlanDayId = day.Id, PlanDay = day, Machine = machine, Effort = effort, From = from, Position = position });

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
            .Where(d => done.ContainsKey(d) || schedule.DayOn(d) is not null || context.Cardio.Any(c => c.Date == d))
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

    // ── Moving sessions ────────────────────────────────────────────────────

    /// <summary>
    /// Makes a date the day of another session: the one given, or else the one the workout logged that day looks like. The session
    /// that was there takes the place the other one leaves in the same week, so none is lost. Other weeks stay as they are.
    /// </summary>
    public async Task<PlanMoveDto> AdjustAsync(Guid userId, DateOnly? on, PlanFocus? focus, DayOfWeek? planDay, bool rest, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        var date = Changeable(context, schedule, on);

        var before = schedule.DayOn(date);
        PlanDay? wanted;
        if (rest) wanted = null;
        else if (planDay is not null || focus is not null)
        {
            // One made for a single date can only move: it is not there to be done twice.
            var fits = schedule.Weekdays.Concat(schedule.Plan.Days.Where(d => d.Own && (d == before || Places(d).Any()))).Where(d => (planDay is null || d.Weekday == planDay) && (focus is null || d.Focus == focus)).ToList();
            if (fits.Count == 0)
                throw new NotFoundException(T("Your plan has no such session.", "Votre planning n'a pas cette séance."));
            wanted = fits.Contains(before!) ? before : fits.OrderBy(d => Rank(d)).First();
        }
        else if (!context.HasTrained(date))
            throw new ValidationException("date", T("Nothing is logged on that day. Say which session it should be.", "Rien n'est noté ce jour-là. Dites quelle séance ce doit être."));
        else if (Recognise(context, schedule, date) is { } seen) wanted = seen;
        else
            return Result(false, T("What was done that day fits no other session of the plan better.", "Ce qui a été fait ce jour-là ne correspond pas mieux à une autre séance du planning."), null);

        if (wanted == before) return Result(false, T("The plan already says so.", "Le planning le prévoit déjà."), null);

        var place = wanted is null ? null : Places(wanted).Cast<DateOnly?>().FirstOrDefault();
        schedule.Place(date, wanted);
        // What is over cannot be caught up on its old day: that one turns into rest.
        var takesIt = place is { } p && p >= context.Today;
        if (place is { } other) schedule.Place(other, takesIt ? before : null);
        schedule.Tidy();
        await unitOfWork.SaveChangesAsync(ct);

        var said = wanted is null
            ? T($"{On(date)} is a rest day now.", $"{On(date)} devient un jour de repos.")
            : T($"{On(date)} is {Name(wanted)} now.", $"{On(date)} devient {Name(wanted)}.");
        if (before is not null && takesIt) said += T($" {Name(before)} moves to {On(place!.Value)}.", $" {Name(before)} passe à {On(place!.Value).ToLowerInvariant()}.");
        var leftOver = takesIt ? null : LeftOver(schedule, date, before);
        if (leftOver is not null) said += T($" {Name(leftOver)} has no place this week any more.", $" {Name(leftOver)} n'a plus de place cette semaine.");
        return Result(true, said, leftOver);

        IEnumerable<DateOnly> Week() => WeekOf(date);

        // Where the session stands this week without having been started: the next one first, else the last one missed.
        IEnumerable<DateOnly> Places(PlanDay day) => Week().Where(d => d != date && schedule.DayOn(d) == day && !IsStarted(context, day, d))
            .OrderBy(d => d < context.Today).ThenBy(d => Math.Abs(d.DayNumber - date.DayNumber));

        int Rank(PlanDay day) => Places(day).Select(d => d < context.Today ? 100 : d.DayNumber - date.DayNumber + 7).DefaultIfEmpty(200).First();

        PlanMoveDto Result(bool changed, string message, PlanDay? left) => new(changed, message, date, left?.Focus, left?.Weekday,
            left is null ? [] : FreeDays(context, schedule, date),
            [.. Week().Where(d => schedule.DayOn(d) is not null).Select(d => Session(context, schedule, d, schedule.DayOn(d)!))]);
    }

    private static DateOnly Changeable(TrainingContext context, PlanSchedule schedule, DateOnly? on)
    {
        var date = on ?? context.Today;
        if (date < schedule.Plan.StartsOn || date > schedule.EndsOn)
            throw new ValidationException("date", T("Your plan does not cover this date.", "Votre planning ne couvre pas cette date."));
        // Older sessions have already decided the weights of today.
        if (date < PlanSchedule.Monday(context.Today).AddDays(-7))
            throw new ValidationException("date", T("Only this week, last week and what is to come can be changed.", "Seules cette semaine, la semaine dernière et la suite peuvent être modifiées."));
        return date;
    }

    /// <summary>
    /// Calls a day finished without some of what it asked for: these exercises and machines, or everything still open when none is named.
    /// What was logged stays as it is, and what was left out does not count as done. <paramref name="reopen"/> takes it back.
    /// </summary>
    public async Task<PlanCloseDto> CloseAsync(Guid userId, DateOnly? on, IReadOnlyList<Guid> exercises, IReadOnlyList<string> machines, bool reopen, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        var date = Changeable(context, schedule, on);
        if (date > context.Today) throw new ValidationException("date", T("This session is still to come.", "Cette séance est encore à venir."));
        var day = schedule.DayOn(date) ?? throw new NotFoundException(T("There is no session on that day.", "Il n'y a pas de séance ce jour-là."));

        var cardio = PlanSchedule.Cardio(day, date);
        var ticks = MatchCardio(cardio, context.Cardio.Where(c => c.Date == date)).Ticks;
        List<(Guid Id, string Name, bool Named, bool Done)> items =
        [
            .. PlanSchedule.Exercises(day, date).Select(e => (e.Id, e.Exercise!.Name(Current), exercises.Contains(e.ExerciseId), context.SetsDone(e.ExerciseId, date) >= e.WeightsKg.Length)),
            .. cardio.Select(c => (c.Id, CardioService.NameOf(c.Machine), machines.Contains(c.Machine), ticks.ContainsKey(c.Id)))
        ];
        foreach (var id in exercises.Where(id => PlanSchedule.Exercises(day, date).All(e => e.ExerciseId != id)))
            throw new NotFoundException(T($"{context.Require(id).Name(Current)} is not in that session.", $"{context.Require(id).Name(Current)} n'est pas dans cette séance."));
        foreach (var machine in machines.Where(m => cardio.All(c => c.Machine != m)))
            throw new NotFoundException(T($"{CardioService.NameOf(machine)} is not in that session.", $"{CardioService.NameOf(machine)} n'est pas dans cette séance."));

        var chosen = items.Where(i => i.Named || exercises.Count + machines.Count == 0).ToList();
        if (reopen) schedule.Plan.Skips.RemoveAll(s => s.Date == date && chosen.Any(i => i.Id == s.ItemId));
        else
        {
            if (!context.HasTrained(date) && context.Cardio.All(c => c.Date != date))
                throw new ConflictException(T("Nothing is logged on that day. Make it a rest day instead.", "Rien n'est noté ce jour-là. Faites-en plutôt un jour de repos."));
            foreach (var item in chosen.Where(i => !i.Done && !schedule.IsSkipped(i.Id, date)))
                schedule.Plan.Skips.Add(new() { PlanId = schedule.Plan.Id, Plan = schedule.Plan, Date = date, ItemId = item.Id });
        }
        await unitOfWork.SaveChangesAsync(ct);

        string[] skipped = [.. items.Where(i => !i.Done && schedule.IsSkipped(i.Id, date)).Select(i => i.Name)];
        string[] open = [.. items.Where(i => !i.Done && !schedule.IsSkipped(i.Id, date)).Select(i => i.Name)];
        var status = Status(context, schedule, date);
        var said = status == SessionStatus.Done ? T($"{On(date)}: session done.", $"{On(date)} : séance terminée.") : T($"{On(date)}: session still open.", $"{On(date)} : séance encore ouverte.");
        if (skipped.Length > 0) said += T($" Left out: {string.Join(", ", skipped)}.", $" Non fait : {string.Join(", ", skipped)}.");
        return new(said, date, status, skipped, open);
    }

    /// <summary>Null when the workout of that date is the one planned, or fits no other session clearly better.</summary>
    public async Task<PlanMismatchDto?> CompareAsync(Guid userId, DateOnly date, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        if (context.Schedule is not { } schedule || date < schedule.Plan.StartsOn || date > schedule.EndsOn) return null;
        return Recognise(context, schedule, date) is { } seen ? new(date, schedule.DayOn(date)?.Focus, seen.Focus, seen.Weekday) : null;
    }

    /// <summary>The other session of the plan that the workout of that date looks like.</summary>
    private static PlanDay? Recognise(TrainingContext context, PlanSchedule schedule, DateOnly date)
    {
        var done = context.TrainedExerciseIds.Where(id => context.SetsDone(id, date) > 0).Select(context.Find).OfType<Exercise>().ToList();
        if (done.Count == 0) return null;
        // An exercise of that session says more than one that only works the same muscle.
        double Fit(PlanDay? day) => day is null ? 0 : done.Average(e =>
            PlanSchedule.Exercises(day, date).Any(x => x.ExerciseId == e.Id) ? 1 : day.Muscles.Contains(e.Muscle) ? 0.7 : 0);

        var planned = schedule.DayOn(date);
        var best = schedule.Weekdays.Where(d => d != planned).OrderByDescending(Fit)
            // Two alike: the one still to come this week.
            .ThenBy(d => ((int)d.Weekday - (int)date.DayOfWeek + 7) % 7).FirstOrDefault();
        return best is not null && Fit(best) >= 0.5 && Fit(best) > Fit(planned) + 0.2 ? best : null;
    }

    private static bool IsStarted(TrainingContext context, PlanDay day, DateOnly date) =>
        PlanSchedule.Exercises(day, date).Any(e => context.SetsDone(e.ExerciseId, date) > 0)
        || PlanSchedule.Cardio(day, date).Any(c => context.Cardio.Any(x => x.Date == date && x.Machine == c.Machine));

    private static IEnumerable<DateOnly> WeekOf(DateOnly date) => Enumerable.Range(0, 7).Select(PlanSchedule.Monday(date).AddDays);

    private static List<DateOnly> FreeDays(TrainingContext context, PlanSchedule schedule, DateOnly date) =>
        [.. WeekOf(date).Where(d => d >= context.Today && d >= schedule.Plan.StartsOn && d <= schedule.EndsOn && schedule.DayOn(d) is null && !context.HasTrained(d))];

    /// <summary>The session of the fixed week that was on that date and now has no day that week, neither as it is nor changed.</summary>
    private static PlanDay? LeftOver(PlanSchedule schedule, DateOnly date, PlanDay? before) =>
        schedule.Origin(before) is { } origin && !WeekOf(date).Any(d => schedule.DayOn(d) is { } day && schedule.Origin(day) == origin
            // Changed so far that it is another session: not legs any more, but cardio.
            && day.Focus == origin.Focus && (day == origin || day.Focus != PlanFocus.Custom || day.Muscles.Any(origin.Muscles.Contains))) ? origin : null;

    private static string On(DateOnly date)
    {
        var s = date.ToString("dddd", System.Globalization.CultureInfo.GetCultureInfo(Current));
        return char.ToUpperInvariant(s[0]) + s[1..];
    }

    private static string Name(PlanDay day) => day.Focus switch
    {
        PlanFocus.Push => "Push",
        PlanFocus.Pull => "Pull",
        PlanFocus.Legs => T("Legs", "Jambes"),
        PlanFocus.Upper => T("Upper body", "Haut du corps"),
        PlanFocus.Lower => T("Lower body", "Bas du corps"),
        PlanFocus.FullBody => T("Full body", "Corps entier"),
        PlanFocus.Chest => T("Chest", "Pectoraux"),
        PlanFocus.Back => T("Back", "Dos"),
        PlanFocus.Shoulders => T("Shoulders", "Épaules"),
        PlanFocus.Arms => T("Arms", "Bras"),
        PlanFocus.LegsAbs => T("Legs and abs", "Jambes et abdos"),
        _ => string.Join(", ", day.Muscles.Select(WorkoutService.MuscleName))
    };

    // ── Changing a weekday ─────────────────────────────────────────────────

    /// <summary>
    /// Replaces the exercises of a weekday from its next session on. New weights follow the exercise to the other days it is on.
    /// Sessions already done keep what they had.
    /// </summary>
    public async Task<PlanDto> SaveDayAsync(Guid userId, DayOfWeek weekday, SavePlanDayRequest request, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        var day = RequireDay(schedule, weekday);
        var shownOn = NextOn(context, schedule, day)
                      ?? throw new ConflictException(T("This plan is over. Make a new one.", "Ce planning est terminé. Créez-en un nouveau."));
        // The weights on screen are those of the next session, which may be in the next period.
        var from = Max(IsDone(context, schedule, context.Today) ? context.Today.AddDays(1) : context.Today,
            schedule.Period(shownOn) > schedule.Period(context.Today) ? schedule.PeriodStart(schedule.Period(shownOn)) : schedule.Plan.StartsOn);

        var before = PlanSchedule.Exercises(day, shownOn);
        var cardio = request.Cardio ?? [.. PlanSchedule.Placed(day, shownOn).Select(c => new PlanCardioInput(c.Cardio.Machine, c.Cardio.Effort, c.At))];
        // Everything of the day in one sequence: the index of an exercise, or null for a cardio.
        var sequence = Enumerable.Range(0, request.Exercises.Count).Cast<int?>().ToList();
        foreach (var c in cardio.OrderBy(c => c.At)) sequence.Insert(Math.Min(c.At, sequence.Count), null);

        var places = new Queue<int>(sequence.Index().Where(x => x.Item is null).Select(x => x.Index));
        var kept = PlanSchedule.Cardio(day, shownOn);
        foreach (var c in cardio.OrderBy(c => c.At))
        {
            var place = places.Dequeue();
            if (kept.FirstOrDefault(k => k.Machine == c.Machine && k.Effort == c.Effort) is { } same)
            {
                same.Position = place;
                kept.Remove(same);
            }
            else Add(day, c.Machine, c.Effort, from, place);
        }
        foreach (var gone in kept)
            if (gone.From >= from) day.Cardio.Remove(gone);
            else gone.Until = from;

        foreach (var gone in before.Where(b => request.Exercises.All(e => e.ExerciseId != b.ExerciseId))) Close(day, gone, from);
        foreach (var (index, input) in request.Exercises.Index())
        {
            var position = sequence.IndexOf(index);
            var exercise = context.Require(input.ExerciseId);
            if (before.FirstOrDefault(b => b.ExerciseId == input.ExerciseId) is { } same && IsSame(schedule, same, shownOn, input)) same.Position = position;
            else
            {
                if (before.FirstOrDefault(b => b.ExerciseId == input.ExerciseId) is { } old) Close(day, old, from);
                Add(day, exercise, input, from, position);
            }
            foreach (var other in schedule.Weekdays.Where(d => d != day))
                foreach (var twin in PlanSchedule.Exercises(other, Max(from, other.From ?? from)).Where(e => e.ExerciseId == input.ExerciseId && !IsSame(schedule, e, shownOn, input)))
                {
                    Close(other, twin, from);
                    Add(other, exercise, input, from, twin.Position);
                }
        }
        await unitOfWork.SaveChangesAsync(ct);
        return ToDto(await loader.LoadAsync(userId, ct));
    }

    /// <summary>Adds, changes, takes out and orders some of a weekday, and leaves the rest as it is.</summary>
    public async Task<PlanDto> ChangeDayAsync(Guid userId, DayOfWeek weekday, PlanEdit edit, Func<SavePlanDayRequest, Task> validate, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        RequireDay(schedule, weekday);
        var now = ToDto(context).Days.First(d => d.Weekday == weekday);
        var items = Sequence([.. now.Exercises.Select(e => new PlanExerciseInput(e.ExerciseId, e.WeightsKg, e.Reps, e.StepKg))],
            [.. now.Cardio.Select(c => new PlanCardioInput(c.Machine, c.Effort, c.At))]);
        Apply(context, items, edit, id => Propose(context, schedule.Plan, context.Require(id)));
        var request = new SavePlanDayRequest(ExercisesOf(items), CardioOf(items));
        await validate(request);
        return await SaveDayAsync(userId, weekday, request, ct);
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

    private static IEnumerable<PlanDay> Ordered(PlanSchedule schedule) => schedule.Weekdays.OrderBy(d => ((int)d.Weekday + 6) % 7);

    /// <summary>The next session of a weekday that is not already done; null when there is none left.</summary>
    private static DateOnly? NextOn(TrainingContext context, PlanSchedule schedule, PlanDay day)
    {
        var from = Max(context.Today, schedule.Plan.StartsOn);
        for (var date = from; date <= schedule.EndsOn; date = date.AddDays(1))
            if (schedule.DayOn(date) == day && !(date == context.Today && IsDone(context, schedule, date))) return date;
        return null;
    }

    private static bool IsDone(TrainingContext context, PlanSchedule schedule, DateOnly date) => Status(context, schedule, date) == SessionStatus.Done;

    private static SessionStatus Status(TrainingContext context, PlanSchedule schedule, DateOnly date)
    {
        if (date > context.Today) return SessionStatus.Upcoming;
        var any = false;
        var all = true;
        if (schedule.DayOn(date) is { } day)
        {
            foreach (var e in PlanSchedule.Exercises(day, date))
            {
                var done = context.SetsDone(e.ExerciseId, date);
                any |= done > 0;
                all &= done >= e.WeightsKg.Length || schedule.IsSkipped(e.Id, date);
            }
            var asked = PlanSchedule.Cardio(day, date);
            if (asked.Count > 0)
            {
                var ticked = MatchCardio(asked, context.Cardio.Where(c => c.Date == date)).Ticks;
                any |= ticked.Count > 0;
                all &= asked.All(c => ticked.ContainsKey(c.Id) || schedule.IsSkipped(c.Id, date));
            }
        }
        return Status(context.Today, date, any, all);
    }

    /// <summary>
    /// Which entry ticks off which cardio of the plan, and those beyond it. One logged any other way takes the place of its machine.
    /// </summary>
    public static (Dictionary<Guid, CardioEntry> Ticks, List<CardioEntry> Extra) MatchCardio(IReadOnlyList<PlanCardio> asked, IEnumerable<CardioEntry> done)
    {
        var ticks = new Dictionary<Guid, CardioEntry>();
        var loose = done.OrderBy(d => d.CreatedAt).ToList();
        foreach (var a in asked)
            if (loose.FirstOrDefault(d => d.PlanCardioId == a.Id) is { } own) ticks[a.Id] = own;
        loose.RemoveAll(ticks.ContainsValue);
        foreach (var a in asked.Where(a => !ticks.ContainsKey(a.Id)))
            if (loose.FirstOrDefault(d => d.Machine == a.Machine) is { } other)
            {
                ticks[a.Id] = other;
                loose.Remove(other);
            }
        return (ticks, loose);
    }

    private static SessionStatus Status(DateOnly today, DateOnly date, bool any, bool all) =>
        any && all ? SessionStatus.Done : date == today ? SessionStatus.Today : date > today ? SessionStatus.Upcoming : any ? SessionStatus.Partial : SessionStatus.Missed;

    private static PlanSessionDto Session(TrainingContext context, PlanSchedule schedule, DateOnly date, PlanDay day) =>
        new(date, day.Focus, Status(context, schedule, date), day.Weekday, day.Own);

    private static PlanDto ToDto(TrainingContext context)
    {
        var schedule = context.Schedule!;
        var (plan, today) = (schedule.Plan, context.Today);
        var sessions = schedule.Sessions().Select(s => Session(context, schedule, s.Date, s.Day)).ToList();
        var nextStep = today < plan.StartsOn ? 1 : schedule.Period(today) + 1;
        return new(plan.Routine, plan.StartsOn, schedule.EndsOn, plan.Weeks, plan.StepWeeks, plan.Sets, plan.Reps, plan.RestSeconds, plan.RepPauseSeconds,
            plan.Ramp, plan.Level, plan.BodyWeightKg, today,
            today < plan.StartsOn ? 0 : Math.Min(plan.Weeks, schedule.Week(today) + 1),
            sessions.Count(s => s.Status == SessionStatus.Done), sessions.Count(s => s.Status == SessionStatus.Missed),
            (int)Math.Round(Burned(context, schedule)),
            nextStep < schedule.Periods ? schedule.PeriodStart(nextStep) : null,
            [.. Ordered(schedule).Select(d => ToDto(schedule, d, NextOn(context, schedule, d) ?? schedule.EndsOn))], sessions);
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
        var cardio = PlanSchedule.Placed(day, on).Select(c =>
        {
            var burned = CardioEnergy.Kcal(c.Cardio.Machine, c.Cardio.Effort, plan.BodyWeightKg);
            kcal += burned;
            seconds += (int)(c.Cardio.Effort.Minutes * 60);
            return new PlanCardioDto(c.Cardio.Id, c.Cardio.Machine, c.Cardio.Effort, c.At, burned);
        }).ToList();
        return new(day.Weekday, day.Focus, day.Muscles, (int)Math.Round(seconds / 60m), (int)Math.Round(kcal), exercises, cardio);
    }

    /// <summary>Everything done since the plan began, asked for or not.</summary>
    private static decimal Burned(TrainingContext context, PlanSchedule schedule) =>
        context.TrainedExerciseIds.Select(context.Find).OfType<Exercise>().Sum(exercise => context.Sessions(exercise.Id)
            .Where(s => s.Date >= schedule.Plan.StartsOn)
            .Sum(s => s.Sets.Count * Effort.KcalPerSet(schedule.Plan, exercise, RepsOn(schedule, exercise.Id, s.Date) ?? (int)Math.Round(s.Sets.Average(x => x.Reps)))))
        + context.Cardio.Where(c => c.Date >= schedule.Plan.StartsOn).Sum(c => CardioEnergy.Kcal(c.Machine, c.Effort, schedule.Plan.BodyWeightKg));

    private static int? RepsOn(PlanSchedule schedule, Guid exerciseId, DateOnly date) =>
        schedule.DayOn(date) is { } day && PlanSchedule.Exercises(day, date).FirstOrDefault(e => e.ExerciseId == exerciseId) is { } planned
            ? schedule.Target(planned, date).Reps : null;

    private static PlanDateDto ToDto(TrainingContext context, PlanSchedule schedule, DateOnly date, Workout? workout)
    {
        var plan = schedule.Plan;
        var day = schedule.DayOn(date);
        var asked = day is null ? [] : PlanSchedule.Exercises(day, date);
        var askedCardio = day is null ? [] : PlanSchedule.Placed(day, date);
        var (any, all) = (false, asked.Count + askedCardio.Count > 0);
        var list = asked.Select(e =>
        {
            var target = schedule.Target(e, date);
            var rows = Match(workout?.Exercises.FirstOrDefault(x => x.ExerciseId == e.ExerciseId)?.Sets ?? [], target.WeightsKg.Count);
            any |= rows.Any(r => r is not null);
            var skipped = schedule.IsSkipped(e.Id, date) && rows.Any(r => r is null);
            all &= skipped || rows.All(r => r is not null);
            return Exercise(e.Exercise!, true, target.Reps, e.StepKg, schedule.IsRaised(e, date),
                [.. rows.Select((r, i) => r is null ? new PlannedSetDto(target.WeightsKg[i], target.Reps, false) : new(r.WeightKg, r.Reps, true))]) with { Skipped = skipped };
        }).ToList();

        foreach (var extra in (workout?.Exercises ?? []).Where(x => asked.All(e => e.ExerciseId != x.ExerciseId)).OrderBy(x => x.Position))
        {
            var sets = Match(extra.Sets, 0);
            if (sets.Count == 0) continue;
            var exercise = extra.Exercise!;
            list.Add(Exercise(exercise, false, (int)Math.Round(sets.Average(s => s!.Reps)), context.Rules(exercise).StepKg, false,
                [.. sets.Select(s => new PlannedSetDto(s!.WeightKg, s.Reps, true))]));
        }

        var (ticks, more) = MatchCardio([.. askedCardio.Select(c => c.Cardio)], context.Cardio.Where(c => c.Date == date));
        var cardio = askedCardio.Select(c => Cardio(c.Cardio, ticks.GetValueOrDefault(c.Cardio.Id), c.At)).ToList();
        any |= ticks.Count > 0;
        all &= cardio.All(c => c.EntryId is not null || c.Skipped);
        foreach (var extra in more) cardio.Add(Cardio(null, extra, list.Count + cardio.Count));

        var status = asked.Count + askedCardio.Count == 0 ? SessionStatus.Done : Status(context.Today, date, any, all);
        return new(date, day?.Focus, day?.Muscles ?? [], Math.Max(0, schedule.Week(date) + 1), status, list, day?.Weekday, cardio, day?.Own ?? false);

        PlannedCardioDto Cardio(PlanCardio? planned, CardioEntry? done, int at)
        {
            var (machine, effort) = (done?.Machine ?? planned!.Machine, done?.Effort ?? planned!.Effort);
            return new(planned?.Id, done?.Id, machine, planned?.Effort, effort, at, CardioEnergy.Kcal(machine, effort, plan.BodyWeightKg), done?.Note,
                done is null && schedule.IsSkipped(planned!.Id, date));
        }

        PlannedExerciseDto Exercise(Exercise e, bool planned, int reps, decimal step, bool raised, IReadOnlyList<PlannedSetDto> sets) =>
            new(e.Id, e.Name(Current), e.Muscle, e.Equipment, planned, sets, raised, step,
                Effort.KcalPerSet(plan, e, reps), Effort.SecondsPerSet(plan, reps), context.Settings(e.Id)?.Note);
    }
}
