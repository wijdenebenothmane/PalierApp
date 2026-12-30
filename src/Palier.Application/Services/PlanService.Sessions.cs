using Palier.Application.Catalog;
using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Planning;
using Palier.Domain.Entities;
using Palier.Domain.Enums;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

/// <summary>Changing what a session holds, and the days of the fixed week.</summary>
public sealed partial class PlanService
{
    /// <summary>An exercise or a cardio, in its place.</summary>
    private sealed record Item(PlanExerciseInput? Exercise, PlanCardioChange? Cardio)
    {
        public bool Is(PlanItemRef r) => r.ExerciseId is { } id ? Exercise?.ExerciseId == id : Cardio is not null && Cardio.Machine == r.Machine;
        public PlanItemRef Ref => new(Exercise?.ExerciseId, Cardio?.Machine);
    }

    // ── One date ───────────────────────────────────────────────────────────

    /// <summary>
    /// Replaces the session of one date. It becomes a session of its own: the fixed week, its other dates and the journal stay as they are.
    /// </summary>
    public async Task<PlanEditDto> SaveSessionAsync(Guid userId, DateOnly date, SaveSessionRequest request, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        Changeable(context, schedule, date);
        var cardio = request.Cardio ?? (schedule.DayOn(date) is { } day ? CardioOf(ItemsOf(schedule, day, date)) : []);
        return await KeepAsync(context, schedule, date, Sequence(request.Exercises, cardio), request.Focus, ct);
    }

    /// <summary>The same, by saying what to change. <paramref name="copy"/> starts from another day of the fixed week, without moving that one.</summary>
    public async Task<PlanEditDto> EditSessionAsync(
        Guid userId, DateOnly? on, SessionStart start, DayOfWeek? copy, PlanFocus? focus, PlanEdit edit, Func<SaveSessionRequest, Task> validate, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        var date = Changeable(context, schedule, on);
        var items = copy is { } weekday ? ItemsOf(schedule, RequireDay(schedule, weekday), date)
            : start == SessionStart.Logged ? await LoggedAsync(context, schedule, date, ct)
            : start == SessionStart.Current && schedule.DayOn(date) is { } now ? ItemsOf(schedule, now, date) : [];
        if (copy is { } from) focus ??= RequireDay(schedule, from) is { Focus: not PlanFocus.Custom } named ? named.Focus : null;
        Apply(context, items, edit, id => Propose(context, schedule.Plan, context.Require(id), date));
        await validate(new(ExercisesOf(items), CardioOf(items), focus));
        return await KeepAsync(context, schedule, date, items, focus, ct);
    }

    /// <summary>Gives a date back what the fixed week has for it.</summary>
    public async Task<PlanEditDto> ResetSessionAsync(Guid userId, DateOnly? on, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        var date = Changeable(context, schedule, on);
        var before = schedule.DayOn(date);
        // A change goes first; what is left may still be the session of another day, moved here.
        var back = before is { Own: true } ? schedule.Origin(before) is { } origin && origin.Until is null ? origin : before.InsteadOfId is null ? null : schedule.UsualDay(date)
            : schedule.UsualDay(date);
        if (back == before)
            return await EditedAsync(context, schedule, date, T("This date already follows the plan.", "Cette date suit déjà le planning."), null, ct);

        schedule.Place(date, back);
        // It may have been put on another day in the meantime: it is not there twice.
        foreach (var other in WeekOf(date).Where(d => d != date && back is not null && schedule.DayOn(d) == back && schedule.UsualDay(d) != back && !IsStarted(context, back, d)))
            schedule.Place(other, before is { Own: false } && LeftOver(schedule, date, before) == before ? before : null);
        schedule.Tidy();
        await unitOfWork.SaveChangesAsync(ct);
        return await EditedAsync(context, schedule, date, back is null
            ? T($"{On(date)} is a rest day again.", $"{On(date)} redevient un jour de repos.")
            : T($"{On(date)} is {Name(back)} again, as in the plan.", $"{On(date)} redevient {Name(back)}, comme dans le planning."), LeftOver(schedule, date, before), ct);
    }

    private async Task<PlanEditDto> KeepAsync(TrainingContext context, PlanSchedule schedule, DateOnly date, List<Item> items, PlanFocus? focus, CancellationToken ct)
    {
        var (plan, before) = (schedule.Plan, schedule.DayOn(date));
        var origin = schedule.Origin(before);
        var (name, muscles) = Called(context, items, focus, before);
        // Always in the plan's time: only the move decides which date has it.
        var own = new PlanDay
        {
            PlanId = plan.Id, Plan = plan, Own = true, InsteadOfId = origin?.Id, Weekday = origin?.Weekday ?? date.DayOfWeek, Focus = name, Muscles = muscles
        };
        Put(context, own, items, plan.StartsOn);
        plan.Days.Add(own);

        // What was closed as "not done" stays so.
        foreach (var skip in plan.Skips.Where(s => s.Date == date).ToList())
        {
            var item = before?.Exercises.FirstOrDefault(e => e.Id == skip.ItemId) is { } e ? own.Exercises.FirstOrDefault(x => x.ExerciseId == e.ExerciseId)?.Id
                : before?.Cardio.FirstOrDefault(c => c.Id == skip.ItemId) is { } m ? own.Cardio.FirstOrDefault(x => x.Machine == m.Machine)?.Id : null;
            if (item is { } id && !schedule.IsSkipped(id, date)) skip.ItemId = id;
            else plan.Skips.Remove(skip);
        }
        schedule.Place(date, own);
        schedule.Tidy();
        await unitOfWork.SaveChangesAsync(ct);
        return await EditedAsync(context, schedule, date,
            T($"{On(date)} has its own session now: {Name(own)}. The plan stays as it is.", $"{On(date)} a maintenant sa propre séance : {Name(own)}. Le planning ne change pas."),
            LeftOver(schedule, date, before), ct);
    }

    private async Task<PlanEditDto> EditedAsync(TrainingContext context, PlanSchedule schedule, DateOnly date, string message, PlanDay? left, CancellationToken ct)
    {
        var workout = await workouts.GetAsync(context.User.Id, date, ct);
        var day = schedule.DayOn(date);
        var any = day is not null || workout is not null || context.Cardio.Any(c => c.Date == date);
        var session = any ? ToDto(context, schedule, date, workout) : null;
        string[] logged = day is null || session is null ? []
            : [.. session.Exercises.Where(e => !e.Planned).Select(e => e.Name), .. session.Cardio.Where(c => c.PlanCardioId is null).Select(c => CardioService.NameOf(c.Machine))];
        return new(message, session, left?.Focus, left?.Weekday, left is null ? [] : FreeDays(context, schedule, date), logged);
    }

    private static List<Item> ItemsOf(PlanSchedule schedule, PlanDay day, DateOnly date) =>
        [.. PlanSchedule.Exercises(day, date).Select(e =>
            {
                var target = schedule.Target(e, date);
                return (e.Position, Item: new Item(new(e.ExerciseId, target.WeightsKg, target.Reps, e.StepKg), null));
            })
            .Concat(PlanSchedule.Cardio(day, date).Select(c => (c.Position, Item: new Item(null, new(c.Machine, c.Effort)))))
            .OrderBy(x => x.Position).Select(x => x.Item)];

    /// <summary>What was really done that day, set for set.</summary>
    private async Task<List<Item>> LoggedAsync(TrainingContext context, PlanSchedule schedule, DateOnly date, CancellationToken ct)
    {
        var items = new List<Item>();
        foreach (var e in (await workouts.GetAsync(context.User.Id, date, ct))?.Exercises.OrderBy(e => e.Position) ?? Enumerable.Empty<WorkoutExercise>())
        {
            var sets = e.Sets.Where(s => !s.IsWarmup).OrderBy(s => s.Position).ToList();
            if (sets.Count == 0) continue;
            var usual = Propose(context, schedule.Plan, context.Require(e.ExerciseId), date);
            items.Add(new(usual with { WeightsKg = [.. sets.Select(s => s.WeightKg)], Reps = sets.Min(s => s.Reps) }, null));
        }
        items.AddRange(context.Cardio.Where(c => c.Date == date).OrderBy(c => c.CreatedAt).Select(c => new Item(null, new(c.Machine, c.Effort))));
        return items.Count > 0 ? items : throw new ValidationException("date", T("Nothing is logged on that day.", "Rien n'est noté ce jour-là."));
    }

    /// <summary>The name asked for, or the one it had while that still fits, or the one that fits what is in it.</summary>
    private static (PlanFocus, Muscle[]) Called(TrainingContext context, List<Item> items, PlanFocus? asked, PlanDay? before)
    {
        var worked = items.Select(i => i.Exercise).OfType<PlanExerciseInput>().Select(e => context.Require(e.ExerciseId).Muscle).ToList();
        var fits = before is not null && worked.Count > 0 && worked.Count(before.Muscles.Contains) * 2 >= worked.Count;
        if (asked is null && fits && before!.Focus != PlanFocus.Custom) return (before.Focus, [.. before.Muscles]);
        Muscle[] all = [.. worked.Distinct()];
        var focus = asked ?? (fits ? before!.Focus : PlanBuilder.Name(all));
        if (focus != PlanFocus.Custom) return (focus, PlanBuilder.Muscles(focus));
        return (focus, items.Any(i => i.Cardio is not null) ? [.. all.Append(Muscle.Cardio).Distinct()] : all);
    }

    // ── Lists ──────────────────────────────────────────────────────────────

    /// <summary>Everything of a day in one sequence.</summary>
    private static List<Item> Sequence(IReadOnlyList<PlanExerciseInput> exercises, IReadOnlyList<PlanCardioInput> cardio)
    {
        var items = exercises.Select(e => new Item(e, null)).ToList();
        foreach (var c in cardio.OrderBy(c => c.At)) items.Insert(Math.Min(c.At, items.Count), new(null, new(c.Machine, c.Effort)));
        return items;
    }

    private static List<PlanExerciseInput> ExercisesOf(List<Item> items) => [.. items.Select(i => i.Exercise).OfType<PlanExerciseInput>()];

    private static List<PlanCardioInput> CardioOf(List<Item> items) =>
        [.. items.Index().Where(x => x.Item.Cardio is not null).Select(x => new PlanCardioInput(x.Item.Cardio!.Machine, x.Item.Cardio.Effort, x.Index))];

    private static void Put(TrainingContext context, PlanDay day, List<Item> items, DateOnly from)
    {
        foreach (var (at, item) in items.Index())
            if (item.Exercise is { } e) Add(day, context.Require(e.ExerciseId), e, from, at);
            else Add(day, item.Cardio!.Machine, item.Cardio.Effort, from, at);
    }

    private static void Apply(TrainingContext context, List<Item> items, PlanEdit edit, Func<Guid, PlanExerciseInput> propose)
    {
        foreach (var swap in edit.Swap ?? [])
        {
            var at = Find(swap.Out);
            if (items.Index().Any(x => x.Index != at && x.Item.Exercise?.ExerciseId == swap.In.ExerciseId))
                throw new ConflictException(T($"{context.Require(swap.In.ExerciseId).Name(Current)} is already in that session.", $"{context.Require(swap.In.ExerciseId).Name(Current)} est déjà dans cette séance."));
            items[at] = Changed(swap.In, items[at].Exercise is { } same && same.ExerciseId == swap.In.ExerciseId ? same : null);
        }
        foreach (var gone in edit.Remove ?? []) items.RemoveAt(Find(gone));
        foreach (var change in edit.Put ?? [])
            if (items.FindIndex(i => i.Exercise?.ExerciseId == change.ExerciseId) is >= 0 and var at) items[at] = Changed(change, items[at].Exercise);
            else items.Add(Changed(change, null));
        foreach (var cardio in edit.Cardio ?? [])
            if (items.FindIndex(i => i.Cardio?.Machine == cardio.Machine) is >= 0 and var at) items[at] = new(null, cardio);
            else items.Add(new(null, cardio));

        var first = new List<Item>();
        foreach (var next in edit.Order ?? [])
        {
            // Named twice: its first place counts.
            if (first.Any(i => i.Is(next))) continue;
            var at = Find(next);
            first.Add(items[at]);
            items.RemoveAt(at);
        }
        items.InsertRange(0, first);

        int Find(PlanItemRef r)
        {
            if (items.FindIndex(i => i.Is(r)) is >= 0 and var at) return at;
            var name = r.ExerciseId is { } id ? context.Require(id).Name(Current) : CardioService.NameOf(r.Machine!);
            throw new NotFoundException(T($"{name} is not in that session.", $"{name} n'est pas dans cette séance."));
        }

        Item Changed(PlanChange change, PlanExerciseInput? now)
        {
            now ??= propose(change.ExerciseId);
            return new(now with { WeightsKg = change.WeightsKg is { Count: > 0 } w ? w : now.WeightsKg, Reps = change.Reps ?? now.Reps }, null);
        }
    }

    // ── The fixed week ─────────────────────────────────────────────────────

    /// <summary>Adds a session to the fixed week, from today on.</summary>
    public async Task<PlanDto> AddDayAsync(Guid userId, PlanDayInput input, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        if (schedule.Weekdays.Any(d => d.Weekday == input.Weekday))
            throw new ConflictException(T("There already is a session on that day. Change it, or choose another day.", "Il y a déjà une séance ce jour-là. Modifiez-la, ou choisissez un autre jour."));
        var plan = schedule.Plan;
        var from = Free(schedule, Max(context.Today, plan.StartsOn), input.Weekday);
        if (from > schedule.EndsOn) throw Over();
        var day = new PlanDay { PlanId = plan.Id, Plan = plan, Weekday = input.Weekday, Focus = input.Focus, Muscles = [.. input.Muscles.Distinct()], From = from };
        Fill(context, plan, day, input, PlanBuilder.Share([day.Muscles], Usual(context), plan.Sets)[0], from);
        if (day.Exercises.Count + day.Cardio.Count == 0)
            throw new ValidationException("exerciseIds", T("Nothing you usually do fits this session. Say which exercises it should have.",
                "Rien de ce que vous faites d'habitude ne va dans cette séance. Dites quels exercices y mettre."));
        plan.Days.Add(day);
        return await SaveWeekAsync(context, schedule, ct);
    }

    /// <summary>Takes a session out of the fixed week, from today on or, once it is started, from tomorrow.</summary>
    public async Task<PlanDto> RemoveDayAsync(Guid userId, DayOfWeek weekday, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        var day = RequireDay(schedule, weekday);
        if (schedule.Weekdays.Count() == 1)
            throw new ConflictException(T("This is the only session of the plan. Delete the plan, or make a new one.", "C'est la seule séance du planning. Supprimez le planning, ou créez-en un nouveau."));
        var from = Max(schedule.Plan.StartsOn, schedule.DayOn(context.Today) == day && IsStarted(context, day, context.Today) ? context.Today.AddDays(1) : context.Today);
        day.Until = from;
        // Where it was moved to, there is rest: another session may stand on its usual day.
        foreach (var move in schedule.Plan.Moves.Where(m => m.Date >= from && m.PlanDayId == day.Id)) (move.PlanDayId, move.PlanDay) = (null, null);
        return await SaveWeekAsync(context, schedule, ct);
    }

    /// <summary>
    /// Moves a session of the fixed week to another weekday; one that is there takes its place. This week already, if that neither
    /// repeats nor loses a session, or else from next Monday. Weights keep climbing as they were.
    /// </summary>
    public async Task<PlanDto> MoveDayAsync(Guid userId, DayOfWeek weekday, DayOfWeek to, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        var day = RequireDay(schedule, weekday);
        if (weekday == to) return ToDto(context);
        var other = schedule.Weekdays.FirstOrDefault(d => d.Weekday == to);

        var first = Max(context.Today, schedule.Plan.StartsOn);
        bool Fits(PlanDay d, DayOfWeek on) => WeekOf(first).Single(x => x.DayOfWeek == on) >= first && !WeekOf(first).Any(x =>
            schedule.Origin(schedule.DayOn(x)) == d && (context.HasTrained(x) || context.Cardio.Any(c => c.Date == x)));
        var from = Fits(day, to) && (other is null || Fits(other, weekday)) ? first : PlanSchedule.Monday(first).AddDays(7);
        from = Free(schedule, Max(from, Max(day.From ?? from, other?.From ?? from)), weekday, to);
        if (from > schedule.EndsOn) throw Over();

        Rehome(schedule, day, to, from);
        if (other is not null) Rehome(schedule, other, weekday, from);
        return await SaveWeekAsync(context, schedule, ct);
    }

    /// <summary>The length of the plan, its rests, and how often weights climb. What was done stays as it was.</summary>
    public async Task<PlanDto> UpdateAsync(Guid userId, UpdatePlanRequest r, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var schedule = Require(context);
        var plan = schedule.Plan;
        if (r.Weeks is { } weeks && schedule.FirstMonday.AddDays(weeks * 7) <= context.Today)
            throw new ValidationException("weeks", T("The plan has already lasted longer than that.", "Le planning a déjà duré plus longtemps."));
        if (r.StepWeeks is { } step && step != plan.StepWeeks)
        {
            // Everything goes on from the weights of today: counted again from the start, they would jump.
            var from = Max(plan.StartsOn, IsDone(context, schedule, context.Today) ? context.Today.AddDays(1) : context.Today);
            var now = schedule.Weekdays.SelectMany(d => PlanSchedule.Exercises(d, Max(context.Today, d.From ?? context.Today)).Where(e => e.From < from)
                .Select(e => (Day: d, Item: e, Target: schedule.Target(e, context.Today)))).ToList();
            foreach (var (day, e, target) in now)
            {
                Close(day, e, from);
                Add(day, e.Exercise!, new(e.ExerciseId, target.WeightsKg, target.Reps, e.StepKg), from, e.Position);
            }
            plan.StepWeeks = step;
        }
        (plan.Weeks, plan.RestSeconds, plan.RepPauseSeconds, plan.BodyWeightKg) =
            (r.Weeks ?? plan.Weeks, r.RestSeconds ?? plan.RestSeconds, r.RepPauseSeconds ?? plan.RepPauseSeconds, r.BodyWeightKg ?? plan.BodyWeightKg);
        return await SaveWeekAsync(context, schedule, ct);
    }

    private async Task<PlanDto> SaveWeekAsync(TrainingContext context, PlanSchedule schedule, CancellationToken ct)
    {
        schedule.Tidy();
        context.User.WeeklySessionsGoal = schedule.Weekdays.Count();
        schedule.Plan.UpdatedAt = DateTime.UtcNow;
        await unitOfWork.SaveChangesAsync(ct);
        return ToDto(await loader.LoadAsync(context.User.Id, ct));
    }

    /// <summary>The same day under another weekday, with the same start for every exercise, so that nothing earned is lost.</summary>
    private static void Rehome(PlanSchedule schedule, PlanDay day, DayOfWeek to, DateOnly from)
    {
        var plan = schedule.Plan;
        var moved = new PlanDay { PlanId = plan.Id, Plan = plan, Weekday = to, Focus = day.Focus, Muscles = [.. day.Muscles], From = from };
        foreach (var e in day.Exercises.Where(e => e.Until is null || e.Until > from))
            Add(moved, e.Exercise!, new(e.ExerciseId, e.WeightsKg, e.Reps, e.StepKg), e.From, e.Position).Until = e.Until;
        foreach (var c in day.Cardio.Where(c => c.Until is null || c.Until > from))
        {
            Add(moved, c.Machine, c.Effort, c.From, c.Position);
            moved.Cardio[^1].Until = c.Until;
        }
        plan.Days.Add(moved);
        day.Until = from;
        foreach (var move in plan.Moves.Where(m => m.Date >= from))
            if (move.PlanDayId == day.Id) (move.PlanDayId, move.PlanDay) = (moved.Id, moved);
            else if (plan.Days.FirstOrDefault(d => d.Own && d.Id == move.PlanDayId && d.InsteadOfId == day.Id) is { } own) (own.InsteadOfId, own.Weekday) = (moved.Id, to);
    }

    /// <summary>The first date from which none of these weekdays still has a session that is on its way out.</summary>
    private static DateOnly Free(PlanSchedule schedule, DateOnly from, params DayOfWeek[] weekdays) =>
        schedule.Plan.Days.Where(d => !d.Own && weekdays.Contains(d.Weekday)).Select(d => d.Until).OfType<DateOnly>().Append(from).Max();

    private static PlanDay RequireDay(PlanSchedule schedule, DayOfWeek weekday) =>
        schedule.Weekdays.FirstOrDefault(d => d.Weekday == weekday) ?? throw new NotFoundException(T("There is no session on that day.", "Il n'y a pas de séance ce jour-là."));

    private static ConflictException Over() => new(T("This plan is over. Make a new one.", "Ce planning est terminé. Créez-en un nouveau."));
}
