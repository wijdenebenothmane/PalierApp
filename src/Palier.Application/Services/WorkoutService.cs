using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Parsing;
using Palier.Application.Progression;
using Palier.Domain.Entities;
using Palier.Domain.Enums;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

public sealed class WorkoutService(
    IWorkoutRepository workouts, IExerciseRepository exercises, IUnitOfWork unitOfWork, TrainingContextLoader loader)
{
    private const int DefaultSets = 3;

    // ── Reading ────────────────────────────────────────────────────────────

    public async Task<IReadOnlyList<WorkoutDto>> ListAsync(Guid userId, DateOnly from, DateOnly to, CancellationToken ct)
    {
        if (to < from || to.DayNumber - from.DayNumber > 400)
            throw new ValidationException("to", T("Choose a period of at most 400 days.", "Choisissez une période de 400 jours maximum."));
        return [.. (await workouts.ListAsync(userId, from, to, ct)).Select(ToDto)];
    }

    public async Task<WorkoutDto?> GetAsync(Guid userId, DateOnly date, CancellationToken ct) =>
        await workouts.GetAsync(userId, date, ct) is { } w ? ToDto(w) : null;

    // ── Logging what was said ──────────────────────────────────────────────

    /// <summary>
    /// Understands the exercises, fills the gaps from last time, then (unless previewing) adds them to the day.
    /// </summary>
    public async Task<LogResultDto> LogAsync(Guid userId, LogWorkoutRequest request, WorkoutSource source, bool save, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var date = CheckDate(request.Date ?? context.Today, context.Today);

        var items = request.Items is { Count: > 0 } given ? given : FromText(request.Text);
        if (items.Count == 0)
            throw new ValidationException("text", T(
                "No exercise found in this text. Try \"Lat pulldown 60kg 3x10\".",
                "Aucun exercice trouvé dans ce texte. Essayez « Tirage vertical 60kg 3x10 »."));

        var workout = await workouts.GetAsync(userId, date, ct);
        var isNewWorkout = workout is null;
        workout ??= new Workout { UserId = userId, Date = date, Source = source };
        workout.Title = Clean(request.Title) ?? workout.Title;
        workout.Notes = Clean(request.Notes) ?? workout.Notes;

        var logged = new List<LoggedExerciseDto>();
        foreach (var draft in Resolve(items, context))
            logged.Add(Add(draft, workout, context, date));

        if (save)
        {
            if (isNewWorkout) workouts.Add(workout);
            else workout.UpdatedAt = DateTime.UtcNow;
            LearnWords(items, context);
            await unitOfWork.SaveChangesAsync(ct);
        }
        return new(save, date, logged, save ? ToDto(workout) : null);
    }

    private sealed record Draft(string Said, Exercise Exercise, bool IsNew, IReadOnlyList<SimilarExercise> Similar, List<LogSet> Sets, string? Note);

    private IEnumerable<Draft> Resolve(IReadOnlyList<LogItem> items, TrainingContext context)
    {
        var drafts = new List<Draft>();
        foreach (var item in items)
        {
            var said = Clean(item.Name) ?? "";
            var matches = said.Length > 0 ? context.Matcher.Search(said) : [];
            var exercise = item.ExerciseId is { } id ? context.Require(id)
                : matches.FirstOrDefault() is { Score: >= ExerciseMatcher.Confident } best ? best.Exercise : null;

            var isNew = exercise is null;
            exercise ??= drafts.FirstOrDefault(d => d.IsNew && d.Said.Equals(said, StringComparison.OrdinalIgnoreCase))?.Exercise
                         ?? NewExercise(said, matches, context.User.Id);

            // "bench 60kg... bench 70kg" is one exercise.
            if (drafts.FirstOrDefault(d => d.Exercise.Id == exercise.Id) is { } same)
            {
                same.Sets.AddRange(item.Sets);
                continue;
            }
            drafts.Add(new(said.Length > 0 ? said : exercise.Name(Current), exercise, isNew,
                [.. matches.Where(m => m.Exercise.Id != exercise.Id).Take(4).Select(m => new SimilarExercise(m.Exercise.Id, m.Exercise.Name(Current), m.Score))],
                [.. item.Sets], Clean(item.Note)));
        }
        return drafts;
    }

    private LoggedExerciseDto Add(Draft draft, Workout workout, TrainingContext context, DateOnly date)
    {
        var exercise = draft.Exercise;
        var rules = context.Rules(exercise);
        var before = context.Sessions(exercise.Id).Where(s => s.Date < date).ToList();
        var previous = before.LastOrDefault();

        var assumptions = new List<string>();
        var warnings = new List<string>();
        var sets = Expand(draft, rules, previous, assumptions);
        var suggestedReps = AddWarnings(sets, rules, previous, warnings);
        if (draft.IsNew)
            assumptions.Insert(0, T(
                $"\"{draft.Said}\" is new: filed under {MuscleName(exercise.Muscle)}. Rename or merge it from its page if that is wrong.",
                $"« {draft.Said} » est nouveau : classé dans {MuscleName(exercise.Muscle)}. Renommez-le ou fusionnez-le depuis sa fiche si besoin."));

        var entry = workout.Exercises.FirstOrDefault(e => e.ExerciseId == exercise.Id);
        if (entry is not null && SameSets(entry.Sets, sets))
        {
            // Claude or a flaky connection may send the same thing twice.
            warnings.Add(T("Already logged that day with the same sets: not added twice.", "Déjà noté ce jour-là avec les mêmes séries : pas ajouté deux fois."));
        }
        else
        {
            if (entry is null)
            {
                entry = new WorkoutExercise { WorkoutId = workout.Id, ExerciseId = exercise.Id, Exercise = exercise, Position = workout.Exercises.Count };
                workout.Exercises.Add(entry);
                if (draft.IsNew) exercises.Add(exercise);
            }
            foreach (var s in sets)
                entry.Sets.Add(new WorkoutSet
                {
                    WorkoutExerciseId = entry.Id, Position = entry.Sets.Count,
                    WeightKg = s.WeightKg, Reps = s.Reps, Rpe = s.Rpe, IsWarmup = s.IsWarmup, IsAssumed = s.IsAssumed
                });
        }
        entry.Note = draft.Note ?? entry.Note;

        var working = entry.Sets.Where(s => !s.IsWarmup).Select(s => new SetPoint(s.WeightKg, s.Reps, s.IsAssumed)).ToList();
        var session = working.Count > 0 ? new SessionPoint(date, working) : null;
        var all = context.Sessions(exercise.Id).Where(s => s.Date != date).Concat(session is null ? [] : [session]).OrderBy(s => s.Date);

        return new(draft.Said, context.ToDto(exercise), draft.IsNew, draft.Similar, sets,
            previous is null ? null : new(previous.Date, [.. previous.Sets.Select(s => new SetDto(s.WeightKg, s.Reps, IsAssumed: s.IsAssumed))]),
            assumptions, warnings,
            session is not null && RecordBook.Best(exercise, before, session) is { } record ? [record] : [],
            context.Progression(exercise, all), suggestedReps);
    }

    /// <summary>Turns "60 kg, 10 reps, 3 sets" into three sets, filling in what was not said.</summary>
    private static List<SetDto> Expand(Draft draft, ProgressionRules rules, SessionPoint? previous, List<string> assumptions)
    {
        var said = draft.Sets.Count > 0 ? draft.Sets : [new LogSet()];
        var working = said.Where(s => !s.IsWarmup).ToList();
        var last = previous?.TopSets.ToList();
        var sets = new List<SetDto>();
        decimal? weight = null;

        foreach (var s in said)
        {
            var weightKnown = (s.WeightKg ?? weight) is not null || rules.Equipment == Equipment.Bodyweight;
            weight = s.WeightKg ?? weight ?? previous?.TopWeightKg ?? 0;
            if (!weightKnown)
                assumptions.Add(previous is null
                    ? T("No weight given: saved as 0 kg.", "Poids non précisé : enregistré à 0 kg.")
                    : T($"No weight given: used last time's {Kg(weight.Value)} kg.", $"Poids non précisé : repris les {Kg(weight.Value)} kg de la dernière fois."));

            // Only a lone group leaves the number of sets open; "60 kg x 10, 70 kg x 8" is one set each.
            var countKnown = s.Count is not null || s.IsWarmup || working.Count > 1;
            var repeatsLast = s.Reps is null && last is { Count: > 0 } && (!countKnown || s.Count == last.Count);
            List<int> reps;
            if (repeatsLast) reps = [.. last!.Select(x => x.Reps)];
            else
            {
                var count = s.Count ?? (countKnown ? 1 : last?.Count ?? DefaultSets);
                reps = [.. Enumerable.Repeat(s.Reps ?? last?[0].Reps ?? rules.RepMin, count)];
            }

            if (s.Reps is null || !countKnown)
                assumptions.Add(Gap(s.Reps is null, !countKnown, reps, last is not null));

            sets.AddRange(reps.Select(r => new SetDto(weight.Value, r, s.Rpe, s.IsWarmup, s.IsAssumed || s.Reps is null || !countKnown || !weightKnown)));
        }
        return sets;
    }

    private static string Gap(bool noReps, bool noSets, List<int> reps, bool fromLast)
    {
        var what = (noReps, noSets) switch
        {
            (true, true) => T("Sets and reps not given", "Séries et reps non précisées"),
            (true, false) => T("Reps not given", "Reps non précisées"),
            _ => T("Number of sets not given", "Nombre de séries non précisé")
        };
        var scheme = reps.Distinct().Count() == 1 ? $"{reps.Count} × {reps[0]}" : string.Join(", ", reps);
        return fromLast
            ? T($"{what}: used {scheme} like last time.", $"{what} : repris {scheme} comme la dernière fois.")
            : T($"{what}: used {scheme}. Correct it if needed.", $"{what} : noté {scheme}. Corrigez si besoin.");
    }

    /// <summary>Returns the reps that were probably meant, if a digit seems to be missing.</summary>
    private static int? AddWarnings(List<SetDto> sets, ProgressionRules rules, SessionPoint? previous, List<string> warnings)
    {
        var working = sets.Where(s => !s.IsWarmup && !s.IsAssumed).ToList();
        if (working.Count == 0) return null;

        var most = working.Max(s => s.Reps);
        if (most <= 2 && rules.RepMin >= 6)
            warnings.Add(most == 1
                ? T($"1 rep per set is unusual here ({rules.RepMin} to {rules.RepMax} expected). Was it 10?", $"1 rep par série, c'est inhabituel ici ({rules.RepMin} à {rules.RepMax} attendues). C'était 10 ?")
                : T($"{most} reps per set is unusual here ({rules.RepMin} to {rules.RepMax} expected). Is that right?", $"{most} reps par série, c'est inhabituel ici ({rules.RepMin} à {rules.RepMax} attendues). C'est bien ça ?"));

        var top = working.Max(s => s.WeightKg);
        if (previous is { TopWeightKg: > 0 } && Math.Abs(top - previous.TopWeightKg) > rules.StepKg * 3 &&
            (top > previous.TopWeightKg * 1.5m || top < previous.TopWeightKg * 0.5m))
            warnings.Add(T($"Last time was {Kg(previous.TopWeightKg)} kg. Is {Kg(top)} kg right?", $"La dernière fois, c'était {Kg(previous.TopWeightKg)} kg. {Kg(top)} kg, c'est bien ça ?"));

        return most == 1 && rules.RepMin >= 6 ? 10 : null;
    }

    private static bool SameSets(List<WorkoutSet> existing, List<SetDto> sets) =>
        existing.OrderBy(s => s.Position).Select(s => (s.WeightKg, s.Reps)).SequenceEqual(sets.Select(s => (s.WeightKg, s.Reps)));

    private static List<LogItem> FromText(string? text) =>
        [.. WorkoutTextParser.Parse(text).Select(e => new LogItem(e.Name, null, [.. e.Groups.SelectMany(g =>
        {
            decimal? weight = g.Bodyweight ? 0 : g.WeightKg;
            return g.Reps.Count > 1
                ? g.Reps.Select(r => new LogSet(weight, r, 1, g.Rpe, g.IsWarmup))
                : [new LogSet(weight, g.Reps.Count == 1 ? g.Reps[0] : null, g.Sets, g.Rpe, g.IsWarmup)];
        })]))];

    private static Exercise NewExercise(string said, IReadOnlyList<ExerciseMatch> matches, Guid userId)
    {
        // Borrow traits from the closest known exercise; the user can change them.
        var closest = matches.FirstOrDefault()?.Exercise;
        var tokens = TextNormalizer.NameTokens(said);
        var equipment = tokens.Contains("dumbbell") ? Equipment.Dumbbell
            : tokens.Contains("barbell") ? Equipment.Barbell
            : tokens.Contains("cable") ? Equipment.Cable
            : tokens.Contains("kettlebell") ? Equipment.Kettlebell
            : closest?.Equipment ?? Equipment.Machine;
        var name = said.Length > 80 ? said[..80] : said;
        return new Exercise
        {
            OwnerId = userId, NameEn = name, NameFr = name, Muscle = closest?.Muscle ?? Muscle.Back, Equipment = equipment,
            RepMin = closest?.RepMin ?? 8, RepMax = closest?.RepMax ?? 12, StepKg = closest?.StepKg ?? 2.5m
        };
    }

    /// <summary>When someone corrects a match, remember their word for next time.</summary>
    private void LearnWords(IReadOnlyList<LogItem> items, TrainingContext context)
    {
        foreach (var item in items)
        {
            if (item.ExerciseId is not { } id || Clean(item.Name) is not { } said || context.Matcher.Best(said)?.Exercise.Id == id) continue;
            var key = string.Concat(TextNormalizer.NameTokens(said));
            if (key.Length == 0) continue;

            foreach (var other in context.Exercises.Select(e => context.Settings(e.Id)).OfType<UserExercise>())
                other.Aliases = [.. other.Aliases.Where(a => string.Concat(TextNormalizer.NameTokens(a)) != key)];

            var settings = context.Settings(id);
            if (settings is null) exercises.Add(settings = new UserExercise { UserId = context.User.Id, ExerciseId = id });
            settings.Aliases = [.. settings.Aliases, said];
        }
    }

    // ── Editing ────────────────────────────────────────────────────────────

    /// <summary>Replaces the whole day. Saving a set by hand confirms it, unless the app says otherwise.</summary>
    public async Task<WorkoutDto?> SaveAsync(Guid userId, DateOnly date, SaveWorkoutRequest request, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        CheckDate(date, context.Today);
        var workout = await workouts.GetAsync(userId, date, ct);
        if (request.Exercises.Count == 0)
        {
            if (workout is not null) workouts.Remove(workout);
            await unitOfWork.SaveChangesAsync(ct);
            return null;
        }

        if (workout is null) workouts.Add(workout = new Workout { UserId = userId, Date = date });
        workout.Title = Clean(request.Title);
        workout.Notes = Clean(request.Notes);
        workout.UpdatedAt = DateTime.UtcNow;
        workout.Exercises.Clear();
        foreach (var e in request.Exercises)
        {
            var exercise = context.Require(e.ExerciseId);
            var entry = new WorkoutExercise
            {
                WorkoutId = workout.Id, ExerciseId = exercise.Id, Exercise = exercise,
                Position = workout.Exercises.Count, Note = Clean(e.Note)
            };
            foreach (var s in e.Sets)
                entry.Sets.Add(new WorkoutSet
                {
                    WorkoutExerciseId = entry.Id, Position = entry.Sets.Count,
                    WeightKg = s.WeightKg, Reps = s.Reps, Rpe = s.Rpe, IsWarmup = s.IsWarmup, IsAssumed = s.IsAssumed
                });
            workout.Exercises.Add(entry);
        }
        await unitOfWork.SaveChangesAsync(ct);
        return ToDto(workout);
    }

    /// <summary>Replaces (or, with no sets, removes) one exercise of a day.</summary>
    public async Task<WorkoutDto?> SetExerciseAsync(
        Guid userId, DateOnly date, Guid exerciseId, IReadOnlyList<SetDto> sets, CancellationToken ct)
    {
        var workout = await workouts.GetAsync(userId, date, ct)
                      ?? throw new NotFoundException(T($"No workout on {date:yyyy-MM-dd}.", $"Aucune séance le {date:yyyy-MM-dd}."));
        if (workout.Exercises.All(e => e.ExerciseId != exerciseId))
            throw new NotFoundException(T("This exercise is not in that workout.", "Cet exercice n'est pas dans cette séance."));

        var kept = ToDto(workout).Exercises
            .Select(e => new SaveWorkoutExercise(e.ExerciseId, e.Note, e.ExerciseId == exerciseId ? sets : e.Sets))
            .Where(e => e.Sets.Count > 0).ToList();
        return await SaveAsync(userId, date, new(workout.Title, workout.Notes, kept), ct);
    }

    public async Task DeleteAsync(Guid userId, DateOnly date, CancellationToken ct)
    {
        var workout = await workouts.GetAsync(userId, date, ct)
                      ?? throw new NotFoundException(T($"No workout on {date:yyyy-MM-dd}.", $"Aucune séance le {date:yyyy-MM-dd}."));
        workouts.Remove(workout);
        await unitOfWork.SaveChangesAsync(ct);
    }

    // ── Helpers ────────────────────────────────────────────────────────────

    internal static DateOnly CheckDate(DateOnly date, DateOnly today)
    {
        if (date > today) throw new ValidationException("date", T("This date is in the future.", "Cette date est dans le futur."));
        if (date.Year < 2000) throw new ValidationException("date", T("This date is too far back.", "Cette date est trop ancienne."));
        return date;
    }

    private static string? Clean(string? text) => string.IsNullOrWhiteSpace(text) ? null : text.Trim();

    public static WorkoutDto ToDto(Workout w)
    {
        var entries = w.Exercises.OrderBy(e => e.Position).Select(e => new WorkoutExerciseDto(
            e.ExerciseId, e.Exercise!.Name(Current), e.Exercise.Muscle, e.Exercise.Equipment, e.Note,
            [.. e.Sets.OrderBy(s => s.Position).Select(s => new SetDto(s.WeightKg, s.Reps, s.Rpe, s.IsWarmup, s.IsAssumed))])).ToList();
        var working = entries.SelectMany(e => e.Sets).Where(s => !s.IsWarmup).ToList();
        return new(w.Id, w.Date, w.Title, w.Notes, w.Source, entries, working.Count, working.Sum(s => s.WeightKg * s.Reps));
    }

    public static string MuscleName(Muscle m) => m switch
    {
        Muscle.Chest => T("chest", "pectoraux"),
        Muscle.Back => T("back", "dos"),
        Muscle.Shoulders => T("shoulders", "épaules"),
        Muscle.Biceps => "biceps",
        Muscle.Triceps => "triceps",
        Muscle.Forearms => T("forearms", "avant-bras"),
        Muscle.Quads => T("quads", "quadriceps"),
        Muscle.Hamstrings => T("hamstrings", "ischios"),
        Muscle.Glutes => T("glutes", "fessiers"),
        Muscle.Calves => T("calves", "mollets"),
        Muscle.Abs => T("abs", "abdos"),
        _ => "cardio"
    };
}
