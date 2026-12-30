using System.ComponentModel;
using FluentValidation;
using ModelContextProtocol;
using ModelContextProtocol.Protocol;
using ModelContextProtocol.Server;
using Palier.Application.Catalog;
using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Localization;
using Palier.Application.Planning;
using Palier.Application.Services;
using Palier.Domain.Entities;
using Palier.Domain.Enums;

namespace Palier.Api.Mcp;

public static class McpSetup
{
    private const string Instructions =
        """
        Palier is the user's gym log. It stores exercises with weight, reps and sets, and tells them when to add weight (progressive overload).

        Logging. The user says or types what they did, often in shorthand and mixing English, French and Tunisian Arabic ("b" or "bel" = with, "w" = and). Voice input may contain mistakes, and line breaks may be lost. Call log_workout with one entry per exercise. Use the user's own words for the name: the server matches them ("long pull" is the seated cable row). Leave out anything they did not say, instead of guessing: the server fills gaps from their last session and marks them as assumed.

        After logging, answer in a few short lines: what was saved, any record, and what to do next time. Always pass on `assumptions` and `warnings` as a question, because those numbers may be wrong. Use fix_sets once the user answers.

        New exercises and machines. Only an admin of Palier can add them, and then everybody has them; the server refuses anyone else. When an admin asks for one, or sends a photo of a machine or an exercise: work out what it is (read the label on the machine too), look it up with search_library using short English words, and show the user the best match with its animation link. If it is not obvious which one it is, ask. Then call add_exercise with that libraryId, so that it gets its instructions; if the library has nothing that is truly the same, leave libraryId out and write the steps yourself in both languages. If the answer says added: false, Palier has it or something very close: tell the user which one, and add it anyway only if they say it is a different one. Then the photo. The one the user sent you cannot be passed on through these tools. Offer to look for a free one with search_photos: look at what comes back, leave out what does not clearly show this machine or exercise, and let the user choose; describe each in a few words and give its link. Call use_photo only with the one they chose. If none fits, or they prefer their own, give them the `addPhotoAt` link: the page has a button to add it. Never copy pictures from search_library, they are not free to use.

        When log_workout answers newExercise: true, the server made an entry for this user alone and guessed `muscle` and `equipment`: correct them with update_exercise if they are wrong. An admin can make it everybody's by calling add_exercise with the same name.

        "What should I lift today?": call get_plan_day. If the user has a training plan it answers with the session, and what they log that day ticks it off. Without a plan, or for "is it time to go heavier?", call whats_next.

        Keeping the plan true. When an answer to log_workout holds `planMismatch`, the user did another session than the one planned, say pull on a push day. Call adjust_plan with that date straight away: it makes that day a pull day and moves push to where pull was. Then say in one sentence what moved. If it answers with `leftOver`, ask whether to put that session on one of `freeDays` or to skip it. To undo, call adjust_plan again with the session that was there. adjust_plan changes single dates only, and only between sessions of the plan. When the user is finished without having done everything, on that day or since last week ("I'm done, I skipped the wrist curl", "mark yesterday as complete"), call close_session: the day then counts as done and what they left out is marked as skipped. Never log sets they did not do to complete a day.

        Changing one date. When the user wants other content on one day only ("I'm tired, make legs 20 min of treadmill and abs", "swap squat for leg press today", "no deadlift tomorrow"), call edit_session: that date gets a session of its own, and the plan does not move. To turn a session into something else, use startFrom Empty and name everything it should have. When they already trained and want the day to be exactly what they did, without the planned exercises left hanging, use startFrom Logged. Choose between the two by this: another session of the plan, moved here: adjust_plan; different content: edit_session. If the answer holds `leftOver`, ask whether to put that session on one of `freeDays` (adjust_plan) or to skip it. `stillLogged` was done that day but is not in the session: it stays in the journal, and only fix_sets with an empty list removes it, if the user says it was a mistake. reset_session goes back to the plan.

        Changing every week. Read get_plan first. change_plan_exercises changes, swaps and orders what a weekday holds, cardio included. add_plan_session, remove_plan_session and move_plan_session change the weekdays. update_plan changes the length, the rests and how often weights go up. create_plan replaces the whole plan: call it once without `save`, show the proposal, and save only after the user agrees. Do not change the plan just because they did something different once. If it is not clear whether a change is for one day or for every week, ask.

        Change only what the user asked for, then say in a sentence or two what the session or the week now looks like.

        Cardio (treadmill, bikes, elliptical, stairs, rower, ski) is not an exercise with sets: call log_cardio, never log_workout, with the minutes and whatever else they said. Pass on the calories and any record.

        Weights are in kg. For dumbbells, the weight of one dumbbell. Bodyweight is 0. Dates are yyyy-MM-dd; leave the date out for today.
        """;

    public static IServiceCollection AddPalierMcp(this IServiceCollection services)
    {
        services.AddMcpServer(o =>
            {
                o.ServerInfo = new() { Name = "palier", Title = "Palier", Version = "1.0.0" };
                o.ServerInstructions = Instructions;
            })
            // Stateless: the host may put the service to sleep, and every call carries its own key.
            .WithHttpTransport(o => o.Stateless = true)
            .WithTools<PalierTools>();
        return services;
    }
}

public sealed record PlanExerciseChange(
    [property: Description("Exercise name in the user's words, or its id.")] string Name,
    [property: Description("One weight per set, in kg, e.g. [40, 40, 40]. Omit if not said: kept, or proposed from what they lift.")] decimal[]? WeightsKg = null,
    [property: Description("Reps of every set. Omit if not said.")] int? Reps = null);

public sealed record PlanSwapChange(
    [property: Description("The exercise that goes, in the user's words.")] string Out,
    [property: Description("The exercise that takes its place.")] string In,
    [property: Description("One weight per set, in kg. Omit if not said: proposed from what they lift.")] decimal[]? WeightsKg = null,
    [property: Description("Reps of every set. Omit if not said.")] int? Reps = null);

public sealed record PlanCardioSpec(
    [property: Description("treadmill, incline-walk, upright-bike, spin-bike, recumbent-bike, air-bike, elliptical, stair-climber, rowing-machine or ski-machine.")] string Machine,
    [property: Description("How long, in minutes.")] decimal Minutes,
    [property: Description("km/h, only if said.")] decimal? SpeedKmh = null,
    [property: Description("Incline in percent, only if said.")] decimal? InclinePercent = null,
    [property: Description("Resistance level, only if said.")] decimal? Level = null);

public sealed record PlanDaySpec(
    [property: Description("The weekday.")] DayOfWeek Weekday,
    [property: Description("What kind of session. Custom for anything else, such as abs and cardio.")] PlanFocus Session,
    [property: Description("Exercises in the order to do them. Omit to let the server choose from what the user usually does; an empty list for a day of cardio alone.")] string[]? Exercises = null,
    [property: Description("Cardio, after the exercises. Omit to keep what that weekday has now.")] PlanCardioSpec[]? Cardio = null,
    [property: Description("Only for Custom without exercises: the muscles to choose for.")] Muscle[]? Muscles = null);

public sealed record SetInput(
    [property: Description("Weight in kg. Omit if not said. 0 for bodyweight. For dumbbells, one dumbbell.")] decimal? WeightKg = null,
    [property: Description("Reps in each of these sets. Omit if not said.")] int? Reps = null,
    [property: Description("How many identical sets. Omit if not said.")] int? Count = null,
    [property: Description("Effort from 1 to 10, only if said.")] decimal? Rpe = null,
    [property: Description("True for warm-up sets: they do not count towards progress.")] bool Warmup = false);

public sealed record ExerciseInput(
    [property: Description("Exercise name in the user's words, e.g. \"lat pull down\", \"développé couché\".")] string Name,
    [property: Description("One entry per different weight or rep count. \"60 kg, 3x10\" is a single entry with count 3; \"10, 10, 8\" is three entries. Empty if only the name was said.")] SetInput[] Sets,
    [property: Description("Anything worth remembering about this exercise today, e.g. \"elbow pain\".")] string? Note = null);

[McpServerToolType]
public sealed class PalierTools(
    WorkoutService workouts, ExerciseService exercises, ProgressService progress, AccountService accounts, PlanService plans, CardioService cardio,
    ICurrentUser user, IServiceProvider services)
{
    private const string ExerciseHelp = "Exercise name in the user's words, or its id.";

    // ── Logging ────────────────────────────────────────────────────────────

    [McpServerTool(Name = "log_workout", Title = "Log a workout")]
    [Description("Saves exercises the user did. Adds to the day if it already has some; sending the same exercise with the same sets again does not duplicate it. " +
                 "Returns what was saved, what had to be assumed, possible mistakes, personal records, and what to do next time.")]
    public Task<object> LogWorkout(
        [Description("One entry per exercise, in the order they were done.")] ExerciseInput[] exercises,
        [Description("yyyy-MM-dd. Omit for today.")] DateOnly? date = null,
        [Description("Name of the session if the user gave one, e.g. \"Pull day\".")] string? title = null,
        [Description("General remark about the session.")] string? notes = null,
        CancellationToken ct = default) =>
        Run(async () => await Logged(await workouts.LogAsync(user.RequireId(), await Valid(new LogWorkoutRequest(date, null,
            [.. exercises.Select(e => new LogItem(e.Name, null, [.. (e.Sets ?? []).Select(s => new LogSet(s.WeightKg, s.Reps, s.Count, s.Rpe, s.Warmup))], e.Note))],
            title, notes), ct), WorkoutSource.Claude, save: true, ct), ct));

    [McpServerTool(Name = "log_workout_text", Title = "Log a workout from raw text")]
    [Description("Same as log_workout, but the server reads the raw text itself, e.g. \"Lat pull down 60kg 10rep b 3 series, face pull b 10kg\". " +
                 "Prefer log_workout: it is more reliable when the text is unusual.")]
    public Task<object> LogWorkoutText(
        [Description("The message exactly as written or transcribed.")] string text,
        [Description("yyyy-MM-dd. Omit for today.")] DateOnly? date = null,
        CancellationToken ct = default) =>
        Run(async () => await Logged(await workouts.LogAsync(user.RequireId(), await Valid(new LogWorkoutRequest(date, text), ct), WorkoutSource.Claude, save: true, ct), ct));

    [McpServerTool(Name = "fix_sets", Title = "Correct an exercise", Idempotent = true)]
    [Description("Replaces every set of one exercise on one day, to correct a mistake or confirm assumed numbers. An empty list removes the exercise from that day.")]
    public Task<object> FixSets(
        [Description(ExerciseHelp)] string exercise,
        [Description("The complete, correct list of sets. Weight and reps are required here.")] SetInput[] sets,
        [Description("yyyy-MM-dd. Omit for today.")] DateOnly? date = null,
        CancellationToken ct = default) =>
        Run(async () =>
        {
            var target = await exercises.FindAsync(user.RequireId(), exercise, ct);
            var full = new List<SetDto>();
            foreach (var s in sets)
            {
                if (s.WeightKg is not { } weight || s.Reps is not { } reps)
                    throw new McpException("fix_sets needs a weight and reps for every set.");
                if (s.Count is < 1 or > 20) throw new McpException("count must be between 1 and 20.");
                full.AddRange(Enumerable.Repeat(await Valid(new SetDto(weight, reps, s.Rpe, s.Warmup), ct), s.Count ?? 1));
            }
            var day = date ?? (await progress.GetBoardAsync(user.RequireId(), ct)).Today;
            var workout = await workouts.SetExerciseAsync(user.RequireId(), day, target.Id, full, ct);
            var next = (await exercises.GetDetailAsync(user.RequireId(), target.Id, ct)).Progression;
            return new { date = day, workout = workout is null ? null : Present(workout), next = next is null ? null : Present(next) };
        });

    [McpServerTool(Name = "log_cardio", Title = "Log cardio", Idempotent = true)]
    [Description("Saves time on a cardio machine, e.g. \"15 min treadmill at 5 km/h, 4.5% incline\". Ticks off the plan if that day asks for this machine. " +
                 "Returns the calories and whether it is the longest ever on it. Sending the same thing again does not duplicate it.")]
    public Task<object> LogCardio(
        [Description("treadmill, incline-walk, upright-bike, spin-bike, recumbent-bike, air-bike, elliptical, stair-climber, rowing-machine or ski-machine.")] string machine,
        [Description("How long, in minutes.")] decimal minutes,
        [Description("km/h, only if said.")] decimal? speedKmh = null,
        [Description("Incline in percent, only if said.")] decimal? inclinePercent = null,
        [Description("Resistance level, or damper of a rower, only if said.")] decimal? level = null,
        [Description("Turns, steps or strokes per minute, only if said.")] decimal? cadence = null,
        [Description("Only if said.")] decimal? watts = null,
        [Description("Only if said.")] decimal? distanceKm = null,
        [Description("Floors climbed, only if said.")] decimal? floors = null,
        [Description("Average heart rate, only if said.")] decimal? heartRate = null,
        [Description("Calories shown by the machine, only if said: otherwise the server estimates.")] decimal? kcal = null,
        [Description("yyyy-MM-dd. Omit for today.")] DateOnly? date = null,
        [Description("Anything worth remembering.")] string? note = null,
        CancellationToken ct = default) =>
        Run(async () =>
        {
            var found = CardioCatalog.Match(machine) ?? throw new McpException($"Unknown machine. Use one of: {string.Join(", ", CardioCatalog.All.Select(m => m.Slug))}.");
            var effort = new CardioEffort
            {
                Minutes = minutes, SpeedKmh = speedKmh, InclinePercent = inclinePercent, Level = level, Cadence = cadence, Watts = watts,
                DistanceKm = distanceKm, Floors = floors, HeartRate = heartRate, Kcal = kcal
            };
            var day = date ?? (await progress.GetBoardAsync(user.RequireId(), ct)).Today;
            var before = (await cardio.ListAsync(user.RequireId(), ct)).Entries.Where(e => e.Machine == found.Slug).ToList();
            var saved = before.FirstOrDefault(e => e.Date == day && e.Effort == effort)
                        ?? await cardio.SaveAsync(user.RequireId(), Guid.CreateVersion7(), await Valid(new SaveCardioRequest(day, found.Slug, effort, note), ct), ct);
            var best = before.Where(e => e.Id != saved.Id).Select(e => e.Effort.Minutes).DefaultIfEmpty(0).Max();
            return new { saved.Date, machine = found.Name, minutes, saved.Kcal, kcalEstimated = kcal is null, longestBeforeMinutes = best > 0 ? best : (decimal?)null, longestEver = best > 0 && minutes > best };
        });

    // ── Reading ────────────────────────────────────────────────────────────

    [McpServerTool(Name = "whats_next", Title = "What to lift next", ReadOnly = true)]
    [Description("The weight and reps to aim for on every exercise the user trains, with the reason. `goHeavier` lists exercises whose review period has passed " +
                 "or whose reps have earned more weight: lead with those. Optionally limited to some exercises or one muscle.")]
    public Task<object> WhatsNext(
        [Description("Only these exercises, in the user's words.")] string[]? only = null,
        [Description("Only this muscle.")] Muscle? muscle = null,
        CancellationToken ct = default) =>
        Run(async () =>
        {
            var board = await progress.GetBoardAsync(user.RequireId(), ct);
            var list = board.Exercises.Where(p => muscle is null || p.Muscle == muscle).ToList();
            if (only is { Length: > 0 })
            {
                var ids = new HashSet<Guid>();
                foreach (var name in only) ids.Add((await exercises.FindAsync(user.RequireId(), name, ct)).Id);
                list = [.. list.Where(p => ids.Contains(p.ExerciseId))];
            }
            return new
            {
                today = board.Today,
                goHeavier = list.Where(p => p.NeedsAttention).Select(Present),
                keepGoing = list.Where(p => !p.NeedsAttention).Select(Present),
                lastWorkout = board.LastWorkout is null ? null : Present(board.LastWorkout)
            };
        });

    [McpServerTool(Name = "get_plan", Title = "The whole training plan", ReadOnly = true)]
    [Description("The fixed week with every exercise and its current weights, how long the plan lasts, the rests, and the sessions of the next two weeks. " +
                 "`onlyThisDate` marks a date with a session of its own. For what is left to do on one day, use get_plan_day.")]
    public Task<object> GetPlan(CancellationToken ct = default) =>
        Run(async () => await plans.GetAsync(user.RequireId(), ct) is { } plan ? Present(plan) : new { hasPlan = false });

    [McpServerTool(Name = "get_plan_day", Title = "Session of the training plan", ReadOnly = true)]
    [Description("What the user's training plan asks for on one day, set by set, what is already done, and the calories. `session` is null on a rest day or without a plan.")]
    public Task<object> GetPlanDay([Description("yyyy-MM-dd. Omit for today.")] DateOnly? date = null, CancellationToken ct = default) =>
        Run(async () =>
        {
            var plan = await plans.GetAsync(user.RequireId(), ct);
            if (plan is null) return new { hasPlan = false, session = (object?)null };
            var day = date ?? plan.Today;
            var found = (await plans.ListDatesAsync(user.RequireId(), day, day, ct)).FirstOrDefault();
            return new
            {
                hasPlan = true, date = day, plan.Week, plan.Weeks,
                session = found is null ? null : (object)new
                {
                    found.Focus, planDay = found.PlanDay, onlyThisDate = found.Own ? true : (bool?)null, found.Status, restBetweenSetsSeconds = plan.RestSeconds, pauseBetweenRepsSeconds = plan.RepPauseSeconds,
                    kcalPlanned = Math.Round(found.Exercises.Where(e => e.Planned).Sum(e => e.KcalPerSet * e.Sets.Count) + found.Cardio.Where(c => c.PlanCardioId is not null).Sum(c => c.Kcal)),
                    kcalBurned = Math.Round(found.Exercises.Sum(e => e.KcalPerSet * e.Sets.Count(s => s.Done)) + found.Cardio.Where(c => c.EntryId is not null).Sum(c => c.Kcal)),
                    cardio = found.Cardio.Select(c => new { machine = CardioService.NameOf(c.Machine), done = c.EntryId is not null, skipped = c.Skipped ? true : (bool?)null, c.Effort, c.Kcal }),
                    exercises = found.Exercises.Select(e => new
                    {
                        e.Name, skipped = e.Skipped ? true : (bool?)null, weightWentUp = e.Raised ? true : (bool?)null, machineNote = e.Note,
                        toDo = Describe([.. e.Sets.Where(s => !s.Done).Select(s => new SetDto(s.WeightKg, s.Reps))]),
                        done = Describe([.. e.Sets.Where(s => s.Done).Select(s => new SetDto(s.WeightKg, s.Reps))])
                    })
                },
                nextSession = plan.Sessions.FirstOrDefault(s => s.Date > day)
            };
        });

    [McpServerTool(Name = "adjust_plan", Title = "Fit the plan to what was done", Destructive = false, Idempotent = true)]
    [Description("Changes which session of the training plan falls on one date. Without a session, it takes the one that the workout logged on that date looks like: " +
                 "log pull on a push day, and that day becomes pull. The session that was there takes the free place in the same week. Only that week changes; the logged sets are never touched. " +
                 "Also for plans ahead: \"legs tomorrow instead\", \"no training on Friday\".")]
    public Task<object> AdjustPlan(
        [Description("yyyy-MM-dd. Omit for today.")] DateOnly? date = null,
        [Description("The session to do that day. Omit to go by what was logged.")] PlanFocus? session = null,
        [Description("Only when the plan has several sessions of that name: the weekday it normally falls on.")] DayOfWeek? planDay = null,
        [Description("True to make it a rest day.")] bool rest = false,
        CancellationToken ct = default) =>
        Run(async () =>
        {
            var r = await plans.AdjustAsync(user.RequireId(), date, session, planDay, rest, ct);
            return new
            {
                r.Changed, r.Message, r.Date, r.LeftOver, r.LeftOverPlanDay, freeDays = r.FreeDays.Count > 0 ? r.FreeDays : null,
                week = r.Week.Select(s => new { s.Date, weekday = s.Date.DayOfWeek, session = s.Focus, s.Status })
            };
        });

    [McpServerTool(Name = "edit_session", Title = "Change the session of one date", Destructive = false, Idempotent = true)]
    [Description("Changes what the session of one date holds, and nothing else: that date gets a session of its own, the plan and all other dates stay as they are. " +
                 "Swaps, takes out, adds, then orders; what is not named stays. Works on a rest day too. Never touches logged sets. For this week, last week and what is to come. Taken back with reset_session.")]
    public Task<object> EditSession(
        [Description("yyyy-MM-dd. Omit for today.")] DateOnly? date = null,
        [Description("Current: change what the date has. Empty: only what is named here, to turn it into another session. Logged: exactly what was done that day.")] SessionStart startFrom = SessionStart.Current,
        [Description("Start from a copy of the session of this weekday of the plan instead, without moving it.")] DayOfWeek? copyOf = null,
        [Description("What to call it. Omit to go by what is in it.")] PlanFocus? session = null,
        [Description("Exercises to swap for another, in the same place.")] PlanSwapChange[]? replace = null,
        [Description("Exercises or cardio machines to take out, in the user's words.")] string[]? remove = null,
        [Description("Exercises to add, or whose weights or reps change.")] PlanExerciseChange[]? put = null,
        [Description("Cardio to add or, on a machine that is already there, to change.")] PlanCardioSpec[]? cardio = null,
        [Description("Exercises and machines to do first, in this order. The others follow as they were.")] string[]? order = null,
        CancellationToken ct = default) =>
        Run(async () => Present(await plans.EditSessionAsync(user.RequireId(), date, startFrom, copyOf, session,
            await Edit(replace, remove, put, cardio, order, ct), async r => await Valid(r, ct), ct)));

    [McpServerTool(Name = "reset_session", Title = "Back to the plan for one date", Destructive = false, Idempotent = true)]
    [Description("Undoes edit_session and adjust_plan on one date: it gets back what the plan has for it. Logged sets stay.")]
    public Task<object> ResetSession([Description("yyyy-MM-dd. Omit for today.")] DateOnly? date = null, CancellationToken ct = default) =>
        Run(async () => Present(await plans.ResetSessionAsync(user.RequireId(), date, ct)));

    [McpServerTool(Name = "close_session", Title = "Finish a session without all of it", Destructive = false, Idempotent = true)]
    [Description("Calls the session of one date finished although some of it was not done: the day counts as done, and what was left out shows as skipped. For today, this week and last week. " +
                 "Logged sets, records and other weeks stay as they are, and a skipped exercise does not count towards its next weight. Can be taken back with reopen.")]
    public Task<object> CloseSession(
        [Description("yyyy-MM-dd. Omit for today.")] DateOnly? date = null,
        [Description("The exercises or cardio machines left out, in the user's words. Omit for everything that is still open.")] string[]? skipped = null,
        [Description("True to take it back.")] bool reopen = false,
        CancellationToken ct = default) =>
        Run(async () =>
        {
            var (ids, machines) = (new List<Guid>(), new List<string>());
            foreach (var name in skipped ?? [])
                if (CardioCatalog.Match(name) is { } machine) machines.Add(machine.Slug);
                else ids.Add((await exercises.FindAsync(user.RequireId(), name, ct)).Id);
            var r = await plans.CloseAsync(user.RequireId(), date, ids, machines, reopen, ct);
            return new { r.Message, r.Date, r.Status, r.Skipped, r.StillOpen };
        });

    [McpServerTool(Name = "change_plan_exercises", Title = "Change the exercises of a plan day", Destructive = true, Idempotent = true)]
    [Description("Swaps, takes out, adds, changes and orders the exercises and cardio of one day of the training plan, for every week from its next session on. What is not named stays as it is, and past sessions keep what they had. " +
                 "New weights also apply on the other days that have the exercise. Only when the user wants it to last: for one date, use edit_session.")]
    public Task<object> ChangePlanExercises(
        [Description("The weekday of the session in the plan: `planDay` of get_plan_day.")] DayOfWeek planDay,
        [Description("Exercises to add, or whose weights or reps change.")] PlanExerciseChange[]? put = null,
        [Description("Exercises or cardio machines to take out, in the user's words.")] string[]? remove = null,
        [Description("Exercises to swap for another, in the same place.")] PlanSwapChange[]? replace = null,
        [Description("Cardio to add or, on a machine that is already there, to change.")] PlanCardioSpec[]? cardio = null,
        [Description("Exercises and machines to do first, in this order. The others follow as they were.")] string[]? order = null,
        CancellationToken ct = default) =>
        Run(async () =>
        {
            if (new Array?[] { put, remove, replace, cardio, order }.All(x => x is not { Length: > 0 })) throw new McpException("Say what to change.");
            var plan = await plans.ChangeDayAsync(user.RequireId(), planDay, await Edit(replace, remove, put, cardio, order, ct), async r => await Valid(r, ct), ct);
            return Present(plan.Days.Single(d => d.Weekday == planDay));
        });

    [McpServerTool(Name = "add_plan_session", Title = "Add a weekday to the plan", Destructive = false)]
    [Description("Adds a session to the fixed week, every week from today on. The weekday must be free.")]
    public Task<object> AddPlanSession([Description("The session to add.")] PlanDaySpec day, CancellationToken ct = default) =>
        Run(async () => Present(await plans.AddDayAsync(user.RequireId(), await Valid(await Read(day, ct), ct), ct)));

    [McpServerTool(Name = "remove_plan_session", Title = "Remove a weekday from the plan", Destructive = true)]
    [Description("Takes a session out of the fixed week for good, from today on. Past sessions stay. For one date only, use adjust_plan with rest.")]
    public Task<object> RemovePlanSession([Description("The weekday of the session in the plan.")] DayOfWeek planDay, CancellationToken ct = default) =>
        Run(async () => Present(await plans.RemoveDayAsync(user.RequireId(), planDay, ct)));

    [McpServerTool(Name = "move_plan_session", Title = "Move a weekday of the plan", Destructive = false)]
    [Description("Moves a session of the fixed week to another weekday, every week. If that day has a session, the two swap. " +
                 "It starts this week if that repeats and loses nothing, or else next Monday: see `next14Days`. For one date only, use adjust_plan.")]
    public Task<object> MovePlanSession(
        [Description("The weekday it is on now.")] DayOfWeek planDay, [Description("The weekday it goes to.")] DayOfWeek to, CancellationToken ct = default) =>
        Run(async () => Present(await plans.MoveDayAsync(user.RequireId(), planDay, to, ct)));

    [McpServerTool(Name = "update_plan", Title = "Plan settings", Destructive = false, Idempotent = true)]
    [Description("Changes how long the plan lasts, the rests, the body weight used for calories, or how many weeks pass before weights go up. Omitted fields stay as they are, and so do sessions and exercises.")]
    public Task<object> UpdatePlan(
        [Description("Length of the plan in weeks, counted from its start (4-104).")] int? weeks = null,
        [Description("Rest between two sets, in seconds.")] int? restSeconds = null,
        [Description("Pause between two reps, in seconds.")] int? repPauseSeconds = null,
        [Description("Weeks at one weight before the next step (1-12).")] int? stepWeeks = null,
        [Description("Body weight in kg.")] decimal? bodyWeightKg = null,
        CancellationToken ct = default) =>
        Run(async () => Present(await plans.UpdateAsync(user.RequireId(), await Valid(new UpdatePlanRequest(weeks, stepWeeks, restSeconds, repPauseSeconds, bodyWeightKg), ct), ct)));

    [McpServerTool(Name = "create_plan", Title = "Make a new plan", Destructive = true)]
    [Description("Makes a new training plan in place of the current one. Without `save` it only answers with the proposal. Saving drops the current plan with its changes to single dates; the journal stays. " +
                 "Show the proposal and save only once the user agrees. To change a few things of the current plan, use the other tools. Settings left out are those of the current plan.")]
    public Task<object> CreatePlan(
        [Description("One entry per training day of the week.")] PlanDaySpec[] days,
        [Description("How long, in weeks (4-104). 52 if there is no plan yet.")] int? weeks = null,
        [Description("Sets of each exercise.")] int? sets = null,
        [Description("Reps of each set.")] int? reps = null,
        [Description("Rest between two sets, in seconds.")] int? restSeconds = null,
        [Description("Weeks at one weight before the next step (1-12).")] int? stepWeeks = null,
        [Description("True when each set is heavier than the one before.")] bool? ramp = null,
        [Description("For the starting weights of exercises never done.")] TrainingLevel? level = null,
        [Description("Body weight in kg. Required for a first plan: ask.")] decimal? bodyWeightKg = null,
        [Description("yyyy-MM-dd, within a month. Omit for today.")] DateOnly? startsOn = null,
        [Description("True to save it, once the user has seen the proposal and agreed.")] bool save = false,
        CancellationToken ct = default) =>
        Run(async () =>
        {
            var now = await plans.GetAsync(user.RequireId(), ct);
            var weight = bodyWeightKg ?? now?.BodyWeightKg ?? throw new McpException("Ask the user for their body weight: starting weights and calories need it.");
            var list = new List<PlanDayInput>();
            foreach (var d in days)
            {
                var day = await Read(d, ct);
                // Said in the proposal too, not only once it is saved.
                list.Add(day.Cardio is null && now?.Days.FirstOrDefault(x => x.Weekday == d.Weekday) is { } before
                    ? day with { Cardio = [.. before.Cardio.Select(c => new PlanCardioInput(c.Machine, c.Effort, c.At))] } : day);
            }
            var request = await Valid(new PlanRequest(PlanRoutine.Custom, list, sets ?? now?.Sets ?? 3, reps ?? now?.Reps ?? 10, restSeconds ?? now?.RestSeconds ?? 90,
                now?.RepPauseSeconds ?? 1, ramp ?? now?.Ramp ?? false, level ?? now?.Level ?? TrainingLevel.Beginner, weight, stepWeeks ?? now?.StepWeeks ?? 4, weeks ?? now?.Weeks ?? 52, startsOn), ct);
            if (save) return Present(await plans.CreateAsync(user.RequireId(), request, ct));
            var draft = await plans.DraftAsync(user.RequireId(), request, ct);
            return new { saved = false, draft.StartsOn, draft.EndsOn, draft.Sessions, fixedWeek = draft.Days.Select(Present), next = "Show this to the user. Once they agree, call create_plan again with save." };
        });

    [McpServerTool(Name = "get_exercise", Title = "Exercise history", ReadOnly = true)]
    [Description("One exercise in detail: recent sessions, time spent at each weight, records and the next target.")]
    public Task<object> GetExercise([Description(ExerciseHelp)] string exercise, CancellationToken ct = default) =>
        Run(async () =>
        {
            var found = await exercises.FindAsync(user.RequireId(), exercise, ct);
            var d = await exercises.GetDetailAsync(user.RequireId(), found.Id, ct);
            return new
            {
                d.Exercise.Id, d.Exercise.Name, d.Exercise.Muscle, d.Exercise.Equipment, d.Exercise.Note,
                repRange = $"{d.Exercise.RepMin}-{d.Exercise.RepMax}", d.Exercise.StepKg, d.Exercise.ReviewDays,
                next = d.Progression is null ? null : Present(d.Progression),
                sessions = d.Sessions.TakeLast(12).Reverse().Select(s => new { s.Date, sets = Describe(s.Sets), estimatedMaxKg = s.E1RmKg }),
                weightSteps = d.Steps.Select(s => new { s.From, s.To, s.WeightKg, s.Sessions }),
                records = d.Records.Take(5).Select(r => new { r.Date, r.Text }),
                howTo = d.HowTo.Count > 0 ? d.HowTo : null, animation = d.AnimationUrl
            };
        });

    [McpServerTool(Name = "list_exercises", Title = "List exercises", ReadOnly = true)]
    [Description("Exercises matching a search, or everything the user has trained and everything that was added when the search is empty.")]
    public Task<object> ListExercises([Description("Words to look for.")] string? search = null, CancellationToken ct = default) =>
        Run(async () => (await exercises.ListAsync(user.RequireId(), search, ct))
            .Where(e => !string.IsNullOrWhiteSpace(search) || e.TimesDone > 0 || e.Custom || e.Shared)
            .Select(e => new { e.Id, e.Name, e.Muscle, e.Equipment, e.TimesDone, e.LastDate, theirWords = e.Aliases, onlyTheirs = e.Custom ? true : (bool?)null, addedByAdmin = e.Shared ? true : (bool?)null }).ToList());

    [McpServerTool(Name = "list_workouts", Title = "Past workouts", ReadOnly = true)]
    [Description("Workouts between two dates, newest first.")]
    public Task<object> ListWorkouts(
        [Description("yyyy-MM-dd")] DateOnly from, [Description("yyyy-MM-dd, included")] DateOnly to, CancellationToken ct = default) =>
        Run(async () => (await workouts.ListAsync(user.RequireId(), from, to, ct)).Select(Present).ToList());

    [McpServerTool(Name = "get_stats", Title = "Training statistics", ReadOnly = true)]
    [Description("Sessions and volume per week, sets per muscle this week against the recent average, streak, weight increases and records.")]
    public Task<object> GetStats([Description("Number of weeks, 4 to 52.")] int weeks = 12, CancellationToken ct = default) =>
        Run(async () => await progress.GetStatsAsync(user.RequireId(), weeks, ct));

    // ── Managing ───────────────────────────────────────────────────────────

    [McpServerTool(Name = "search_library", Title = "Search the exercise library", ReadOnly = true)]
    [Description("Looks through 1,324 known exercises to recognise one, for instance from a photo, before adding it. These are not in the app: to see what the app has, use list_exercises.")]
    public Task<object> SearchLibrary(
        [Description("A few English words: movement, position, equipment. E.g. \"seated leg curl machine\", \"cable fly\". Fewer words find more.")] string words) =>
        Run(() => Task.FromResult<object>(ExerciseLibrary.Search(words).Select(x => new
        {
            libraryId = x.Id, x.Name, x.Equipment, worksMost = x.Target, alsoWorks = x.Helpers, animation = x.AnimationUrl,
            firstSteps = string.Join(" ", x.En.Take(3))
        }).ToList()));

    [McpServerTool(Name = "add_exercise", Title = "Add an exercise or machine for everybody", Destructive = false, Idempotent = true)]
    [Description("Admins only. Adds an exercise or a machine that Palier does not have yet, for everybody who uses Palier. " +
                 "Nothing is added when the list already has it, or something very close, under any of the names given: that exercise comes back with added: false. " +
                 "Only for exercises: to record sets, use log_workout.")]
    public Task<object> AddExercise(
        [Description("Its name as the user should see it in the app, in their language, e.g. \"Hip thrust machine\", \"Presse à cuisses 45°\".")] string name,
        [Description("The muscle it works most. Ask if you cannot tell.")] Muscle muscle,
        [Description("What it is done with. machine: plates or a stack on a guided path; cable: a pulley.")] Equipment equipment,
        [Description("The name in the other language: French if `name` is English, English if it is French. Always give it.")] string? otherName = null,
        [Description("From search_library, only if it is the same exercise. Brings the instructions in both languages.")] string? libraryId = null,
        [Description("Steps in English, one or two sentences each, if there is no libraryId.")] string[]? howToEn = null,
        [Description("The same steps in French.")] string[]? howToFr = null,
        [Description("Other muscles that clearly help. They count for half in the weekly statistics.")] Muscle[]? alsoWorks = null,
        [Description("Other names people give to it, so that it is recognised for everybody.")] string[]? alsoCalled = null,
        [Description("Bottom of the rep range. Omit if not said: 8.")] int? repMin = null,
        [Description("Top of the rep range: reaching it on every set earns more weight. Omit if not said: 12.")] int? repMax = null,
        [Description("Smallest increase available, in kg. Omit if not said: the usual one for this equipment.")] decimal? stepKg = null,
        [Description("This user's own machine settings, if said: seat height, grip, pin. Nobody else sees them.")] string? note = null,
        [Description("True only after the user said that it is not the similar exercise an earlier call returned.")] bool confirmedDifferent = false,
        CancellationToken ct = default) =>
        Run(async () =>
        {
            var r = await exercises.AddAsync(user.RequireId(), await Valid(new CreateExerciseRequest(
                name, muscle, equipment, repMin, repMax, stepKg, alsoWorks, alsoCalled?.OfType<string>().ToArray(), note,
                otherName, libraryId, howToEn?.OfType<string>().ToArray(), howToFr?.OfType<string>().ToArray()), ct), confirmedDifferent, ct);
            var d = await exercises.GetDetailAsync(user.RequireId(), r.Exercise.Id, ct);
            return new
            {
                r.Added, r.Message,
                exercise = new
                {
                    r.Exercise.Id, r.Exercise.Name, r.Exercise.NameEn, r.Exercise.NameFr, r.Exercise.Muscle, alsoWorks = r.Exercise.SecondaryMuscles, r.Exercise.Equipment,
                    repRange = $"{r.Exercise.RepMin}-{r.Exercise.RepMax}", r.Exercise.StepKg, r.Exercise.Note, r.Exercise.TimesDone,
                    d.HowTo, animation = d.AnimationUrl, hasPhoto = r.Exercise.Picture is not null
                },
                addPhotoAt = r.Exercise is { Shared: true, Picture: null } ? PageOf(r.Exercise.Id) : null,
                similar = r.Similar.Count > 0 ? r.Similar.Select(s => s.Name) : null
            };
        });

    [McpServerTool(Name = "search_photos", Title = "Search free photos", ReadOnly = true, OpenWorld = true)]
    [Description("Admins only. Finds photos on the web that may be reused when their author is named, for an exercise added for everybody. Shows up to 4. " +
                 "Often there is nothing that fits, and titles can be wrong (a staircase called \"leg press machine\"): judge by the picture, never by the title, before offering any. Few searches a day are allowed, so do not try many variants.")]
    public Task<object> SearchPhotos(
        [Description("Short English words that name the machine, e.g. \"leg press machine\". Say machine, barbell or gym, to stay on the subject.")] string words, CancellationToken ct = default) =>
        Run(async () =>
        {
            var found = await exercises.SearchPhotosAsync(user.RequireId(), words, 4, ct);
            if (found.Count == 0) return new { found = 0 };
            var answer = new List<ContentBlock>();
            foreach (var (photo, preview) in found)
            {
                answer.Add(new TextContentBlock { Text = $"photoId {photo.Id}: {photo.Credit}. {photo.Page}" });
                answer.Add(ImageContentBlock.FromBytes(preview, ExerciseService.IsJpeg(preview) ? "image/jpeg" : "image/png"));
            }
            return new CallToolResult { Content = answer };
        });

    [McpServerTool(Name = "use_photo", Title = "Use a free photo", Destructive = false, Idempotent = true, OpenWorld = true)]
    [Description("Admins only. Gives an exercise that was added for everybody a photo from search_photos, with its author's name under it. It replaces the photo before. Only after the user chose it.")]
    public Task<object> UsePhoto(
        [Description(ExerciseHelp)] string exercise, [Description("From search_photos.")] Guid photoId, CancellationToken ct = default) =>
        Run(async () =>
        {
            var found = await exercises.FindAsync(user.RequireId(), exercise, ct);
            await exercises.UsePhotoAsync(user.RequireId(), found.Id, photoId, ct);
            var d = await exercises.GetDetailAsync(user.RequireId(), found.Id, ct);
            return new { exercise = d.Exercise.Name, credit = d.PictureCredit, seeItAt = PageOf(found.Id) };
        });

    [McpServerTool(Name = "remove_exercise", Title = "Remove an added exercise", Destructive = true)]
    [Description("Takes back an exercise that was added by mistake and that nobody has logged. Confirm with the user first. An admin can remove those added for everybody. " +
                 "For a duplicate with history, use merge_exercise.")]
    public Task<object> RemoveExercise([Description(ExerciseHelp)] string exercise, CancellationToken ct = default) =>
        Run(async () =>
        {
            var found = await exercises.FindAsync(user.RequireId(), exercise, ct);
            await exercises.RemoveAsync(user.RequireId(), found.Id, ct);
            return new { removed = found.Name };
        });

    [McpServerTool(Name = "delete_workout", Title = "Delete a workout", Destructive = true)]
    [Description("Permanently deletes a whole day. To remove a single exercise, use fix_sets with an empty list. Confirm with the user first.")]
    public Task<object> DeleteWorkout([Description("yyyy-MM-dd")] DateOnly date, CancellationToken ct = default) =>
        Run(async () =>
        {
            await workouts.DeleteAsync(user.RequireId(), date, ct);
            return new { deleted = date };
        });

    [McpServerTool(Name = "update_exercise", Title = "Exercise settings", Idempotent = true)]
    [Description("Changes how one exercise progresses for this user: rep range, smallest weight step, days before the reminder, machine note, muting. " +
                 "Use alsoCalled when the user says a word that matched the wrong exercise. Omitted fields stay as they are. " +
                 "The name, muscles, equipment and instructions can only be changed on added exercises; on those everybody has, only by an admin.")]
    public Task<object> UpdateExercise(
        [Description(ExerciseHelp)] string exercise,
        [Description("Bottom of the rep range.")] int? repMin = null,
        [Description("Top of the rep range: reaching it on every set earns more weight.")] int? repMax = null,
        [Description("Smallest increase available, in kg.")] decimal? stepKg = null,
        [Description("Days at the same weight before the reminder (3-90).")] int? reviewDays = null,
        [Description("Machine settings: seat height, grip, pin.")] string? note = null,
        [Description("True to never be reminded about it.")] bool? muted = null,
        [Description("Another name the user gives to this exercise.")] string? alsoCalled = null,
        [Description("Hide the reminder for this many days; 0 to show it again.")] int? snoozeDays = null,
        [Description("New name, in the user's language.")] string? name = null,
        [Description("New name in the other one of English and French.")] string? otherName = null,
        [Description("From search_library: replaces the instructions and the animation link.")] string? libraryId = null,
        [Description("All the steps in English.")] string[]? howToEn = null,
        [Description("All the steps in French.")] string[]? howToFr = null,
        [Description("The muscle it works most.")] Muscle? muscle = null,
        [Description("Every other muscle that helps; an empty list for none.")] Muscle[]? alsoWorks = null,
        [Description("What it is done with.")] Equipment? equipment = null,
        CancellationToken ct = default) =>
        Run(async () =>
        {
            var found = await exercises.FindAsync(user.RequireId(), exercise, ct);
            if (snoozeDays is { } days) await exercises.SnoozeAsync(user.RequireId(), found.Id, days, ct);
            var updated = await exercises.UpdateAsync(user.RequireId(), found.Id, await Valid(new UpdateExerciseRequest(
                Name: name, Muscle: muscle, Equipment: equipment, SecondaryMuscles: alsoWorks, OtherName: otherName, LibraryId: libraryId,
                HowToEn: howToEn?.OfType<string>().ToArray(), HowToFr: howToFr?.OfType<string>().ToArray(),
                RepMin: repMin, RepMax: repMax, StepKg: stepKg, ReviewDays: reviewDays, Note: note, Muted: muted,
                Aliases: alsoCalled is null ? null : [.. found.Aliases, alsoCalled]), ct), ct);
            return (object)updated;
        });

    [McpServerTool(Name = "merge_exercise", Title = "Merge a duplicate exercise", Destructive = true)]
    [Description("Moves the history of an exercise that was created by mistake into the right one, then removes it. Only works on exercises the user created.")]
    public Task<object> MergeExercise(
        [Description("The duplicate.")] string duplicate, [Description("The exercise to keep.")] string into, CancellationToken ct = default) =>
        Run(async () => (object)await exercises.MergeAsync(user.RequireId(),
            (await exercises.FindAsync(user.RequireId(), duplicate, ct)).Id, (await exercises.FindAsync(user.RequireId(), into, ct)).Id, ct));

    [McpServerTool(Name = "update_preferences", Title = "Preferences", Idempotent = true)]
    [Description("Reads or changes the user's preferences. Call without arguments to read them.")]
    public Task<object> UpdatePreferences(
        [Description("Days at the same weight before being told to go heavier (3-90, 14 by default).")] int? reviewDays = null,
        [Description("Sessions per week to aim for (1-7).")] int? weeklySessionsGoal = null,
        [Description("Reminders on or off.")] bool? notificationsEnabled = null,
        [Description("Hour of the day for reminders (0-23).")] int? notifyHour = null,
        CancellationToken ct = default) =>
        Run(async () => (object)await accounts.UpdateProfileAsync(user.RequireId(), await Valid(new UpdateProfileRequest(
            ReviewDays: reviewDays, WeeklySessionsGoal: weeklySessionsGoal, NotificationsEnabled: notificationsEnabled, NotifyHour: notifyHour), ct), ct));

    // ── Compact shapes: what Claude needs to answer, nothing more ──────────

    private async Task<object> Logged(LogResultDto r, CancellationToken ct) => Present(r, await plans.CompareAsync(user.RequireId(), r.Date, ct));

    private static object Present(LogResultDto r, PlanMismatchDto? mismatch) => new
    {
        date = r.Date,
        planMismatch = mismatch is null ? null : new { planned = mismatch.Planned?.ToString() ?? "Rest", looksLike = mismatch.LooksLike, planDay = mismatch.PlanDay, next = "Call adjust_plan with this date." },
        exercises = r.Exercises.Select(e => new
        {
            said = e.Said,
            savedAs = e.Exercise.Name,
            newExercise = e.IsNew ? true : (bool?)null,
            muscle = e.IsNew ? e.Exercise.Muscle : (Muscle?)null,
            equipment = e.IsNew ? e.Exercise.Equipment : (Equipment?)null,
            similar = e.IsNew && e.Similar.Count > 0 ? e.Similar.Select(s => s.Name) : null,
            sets = Describe(e.Sets),
            lastTime = e.Previous is null ? null : $"{e.Previous.Date:yyyy-MM-dd}: {Describe(e.Previous.Sets)}",
            assumptions = e.Assumptions.Count > 0 ? e.Assumptions : null,
            warnings = e.Warnings.Count > 0 ? e.Warnings : null,
            record = e.Records.FirstOrDefault()?.Text,
            nextTime = e.Next is null ? null : Present(e.Next)
        })
    };

    private static object Present(PlanDto p) => new
    {
        hasPlan = true, p.StartsOn, p.EndsOn, p.Week, p.Weeks, weeksPerWeight = p.StepWeeks, nextWeightStepOn = p.NextStepOn,
        restBetweenSetsSeconds = p.RestSeconds, pauseBetweenRepsSeconds = p.RepPauseSeconds, p.BodyWeightKg,
        fixedWeek = p.Days.Select(Present),
        next14Days = p.Sessions.Where(s => s.Date >= p.Today && s.Date < p.Today.AddDays(14))
            .Select(s => new { s.Date, weekday = s.Date.DayOfWeek, session = s.Focus, s.PlanDay, s.Status, onlyThisDate = s.Own ? true : (bool?)null })
    };

    private static object Present(PlanWeekdayDto d) => new
    {
        planDay = d.Weekday, d.Focus, d.Minutes,
        exercises = d.Exercises.Select(e => new { e.Name, sets = Describe([.. e.WeightsKg.Select(w => new SetDto(w, e.Reps))]) }),
        cardio = d.Cardio.Count > 0 ? d.Cardio.Select(c => new { machine = CardioService.NameOf(c.Machine), place = c.At + 1, c.Effort }) : null
    };

    private static object Present(PlanEditDto r) => new
    {
        r.Message, date = r.Session?.Date, session = r.Session?.Focus, r.Session?.Status, onlyThisDate = r.Session?.Own is true ? true : (bool?)null,
        exercises = r.Session?.Exercises.Where(e => e.Planned).Select(e => new
        {
            e.Name, sets = Describe([.. e.Sets.Select(s => new SetDto(s.WeightKg, s.Reps))]), setsDone = e.Sets.Count(s => s.Done)
        }),
        cardio = r.Session?.Cardio.Where(c => c.PlanCardioId is not null).Select(c => new { machine = CardioService.NameOf(c.Machine), place = c.At + 1, done = c.EntryId is not null, c.Effort }),
        stillLogged = r.StillLogged.Count > 0 ? r.StillLogged : null,
        r.LeftOver, r.LeftOverPlanDay, freeDays = r.FreeDays.Count > 0 ? r.FreeDays : null
    };

    private static object Present(ProgressionDto p) => new
    {
        exercise = p.Name, status = p.Status, advice = p.Headline, why = p.Reason,
        now = $"{Lang.Kg(p.CurrentWeightKg)} kg x {string.Join(", ", p.CurrentReps)}",
        targetKg = p.NextWeightKg, targetReps = $"{p.TargetRepsMin}-{p.TargetRepsMax}",
        daysAtThisWeight = p.DaysAtWeight, reviewOn = p.DueOn, lastTrained = p.LastDate, machineNote = p.Note, snoozedUntil = p.SnoozedUntil
    };

    private static object Present(WorkoutDto w) => new
    {
        w.Date, w.Title, w.Notes, volumeKg = w.VolumeKg,
        exercises = w.Exercises.Select(e => new { e.Name, sets = Describe(e.Sets), e.Note })
    };

    /// <summary>"3 x 10 @ 60 kg, 1 x 8 @ 62.5 kg (assumed)"</summary>
    private static string Describe(IReadOnlyList<SetDto> sets)
    {
        var parts = new List<(SetDto Set, int Count)>();
        foreach (var s in sets)
            if (parts.Count > 0 && parts[^1].Set == s) parts[^1] = (s, parts[^1].Count + 1);
            else parts.Add((s, 1));
        return string.Join(", ", parts.Select(p =>
            $"{p.Count} x {p.Set.Reps} @ {Lang.Kg(p.Set.WeightKg)} kg" + (p.Set.IsWarmup ? " (warm-up)" : "") + (p.Set.IsAssumed ? " (assumed)" : "")));
    }

    // ── Reading what Claude says about a plan ──────────────────────────────

    private async Task<Guid> IdOf(string name, CancellationToken ct) => (await exercises.FindAsync(user.RequireId(), name, ct)).Id;

    private async Task<PlanItemRef> Ref(string name, CancellationToken ct) =>
        CardioCatalog.Match(name) is { } machine ? new(null, machine.Slug) : new(await IdOf(name, ct));

    private static PlanCardioChange Read(PlanCardioSpec c) => new(
        CardioCatalog.Match(c.Machine)?.Slug ?? throw new McpException($"Unknown machine. Use one of: {string.Join(", ", CardioCatalog.All.Select(m => m.Slug))}."),
        new() { Minutes = c.Minutes, SpeedKmh = c.SpeedKmh, InclinePercent = c.InclinePercent, Level = c.Level });

    private async Task<PlanEdit> Edit(PlanSwapChange[]? replace, string[]? remove, PlanExerciseChange[]? put, PlanCardioSpec[]? cardio, string[]? order, CancellationToken ct)
    {
        var (swaps, gone, changes, first) = (new List<PlanSwap>(), new List<PlanItemRef>(), new List<PlanChange>(), new List<PlanItemRef>());
        foreach (var c in replace ?? []) swaps.Add(new(await Ref(c.Out, ct), new(await IdOf(c.In, ct), c.WeightsKg, c.Reps)));
        foreach (var name in remove ?? []) gone.Add(await Ref(name, ct));
        foreach (var c in put ?? []) changes.Add(new(await IdOf(c.Name, ct), c.WeightsKg, c.Reps));
        foreach (var name in order ?? []) first.Add(await Ref(name, ct));
        return new(swaps, gone, changes, [.. (cardio ?? []).Select(Read)], first);
    }

    private async Task<PlanDayInput> Read(PlanDaySpec d, CancellationToken ct)
    {
        List<Guid>? ids = null;
        var muscles = PlanBuilder.Muscles(d.Session).ToList();
        if (d.Exercises is not null)
        {
            ids = [];
            foreach (var name in d.Exercises)
            {
                var found = await exercises.FindAsync(user.RequireId(), name, ct);
                ids.Add(found.Id);
                if (d.Session == PlanFocus.Custom) muscles.Add(found.Muscle);
            }
        }
        if (d.Session == PlanFocus.Custom && d.Muscles is not null) muscles.AddRange(d.Muscles);
        if (d.Session == PlanFocus.Custom && d.Cardio is { Length: > 0 }) muscles.Add(Muscle.Cardio);
        return new(d.Weekday, d.Session, [.. muscles.Distinct()], null, ids,
            d.Cardio is null ? null : [.. d.Cardio.Select(Read).Select((c, i) => new PlanCardioInput(c.Machine, c.Effort, (ids?.Count ?? 20) + i))]);
    }

    // ── Plumbing ───────────────────────────────────────────────────────────

    /// <summary>The exercise on the site: at Site:Url, or else at the same address as these tools.</summary>
    private string? PageOf(Guid id) =>
        services.GetRequiredService<IConfiguration>()["Site:Url"] is { Length: > 0 } site ? $"{site.TrimEnd('/')}/exercise/{id}"
        : services.GetRequiredService<IHttpContextAccessor>().HttpContext?.Request is { } r ? $"{r.Scheme}://{r.Host}/exercise/{id}" : null;

    private async Task<T> Valid<T>(T request, CancellationToken ct) where T : class
    {
        var result = await services.GetRequiredService<IValidator<T>>().ValidateAsync(request, ct);
        return result.IsValid ? request : throw new McpException(string.Join(" ", result.Errors.Select(e => $"{e.PropertyName}: {e.ErrorMessage}")));
    }

    /// <summary>Answers in the account's language and turns business errors into messages Claude can act on.</summary>
    private async Task<object> Run(Func<Task<object>> action)
    {
        Lang.Use(user.Language ?? Lang.English);
        try { return await action(); }
        catch (AppException e) { throw new McpException(e.Message); }
    }
}
