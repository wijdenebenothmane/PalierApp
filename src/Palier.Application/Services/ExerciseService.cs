using System.Security.Cryptography;
using Palier.Application.Catalog;
using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Parsing;
using Palier.Application.Progression;
using Palier.Domain.Entities;
using Palier.Domain.Enums;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

public sealed class ExerciseService(
    IExerciseRepository exercises, IWorkoutRepository workouts, IUnitOfWork unitOfWork, TrainingContextLoader loader, Admins admins, IPhotoLibrary photos)
{
    /// <summary>The app makes the photo small before it sends it.</summary>
    public const int MaxPictureBytes = 2 << 20;

    /// <summary>Trained exercises first (most recent on top), then the rest alphabetically.</summary>
    public async Task<IReadOnlyList<ExerciseDto>> ListAsync(Guid userId, string? search, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        if (!string.IsNullOrWhiteSpace(search))
            return [.. context.Matcher.Search(search, 20).Select(m => context.ToDto(m.Exercise))];
        return [.. context.Exercises.Select(context.ToDto)
            .OrderByDescending(e => e.LastDate).ThenBy(e => e.Name, StringComparer.CurrentCultureIgnoreCase)];
    }

    /// <summary>By id, or by the name someone would say.</summary>
    public async Task<ExerciseDto> FindAsync(Guid userId, string nameOrId, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        return context.ToDto(Resolve(context, nameOrId));
    }

    public static Exercise Resolve(TrainingContext context, string nameOrId)
    {
        if (Guid.TryParse(nameOrId, out var id)) return context.Require(id);
        if (context.Matcher.Best(nameOrId) is { } match) return match.Exercise;
        var close = context.Matcher.Search(nameOrId, 3).Select(m => m.Exercise.Name(Current)).ToList();
        throw new NotFoundException(close.Count == 0
            ? T($"No exercise called \"{nameOrId}\".", $"Aucun exercice nommé « {nameOrId} ».")
            : T($"No exercise called \"{nameOrId}\". Close ones: {string.Join(", ", close)}.", $"Aucun exercice nommé « {nameOrId} ». Proches : {string.Join(", ", close)}."));
    }

    public async Task<ExerciseDetailDto> GetDetailAsync(Guid userId, Guid id, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct, id);
        var exercise = context.Require(id);
        var sessions = context.Sessions(id);
        var rows = context.Rows(id).ToLookup(r => r.Date);

        return new(context.ToDto(exercise), context.Progression(exercise),
            [.. sessions.Select(s => new SessionPointDto(s.Date, s.TopWeightKg,
                [.. rows[s.Date].Select(r => new SetDto(r.WeightKg, r.Reps, r.Rpe, r.IsWarmup, r.IsAssumed))], s.VolumeKg, s.BestE1Rm))],
            StepsOf(sessions), [.. RecordBook.Standing(exercise, sessions)],
            Current == French ? exercise.HowToFr : exercise.HowToEn,
            exercise.LibraryId is { } known ? ExerciseLibrary.Find(known)?.AnimationUrl : null,
            exercise.PictureCredit, exercise.PicturePage);
    }

    /// <summary>Consecutive sessions at one weight form one step of the staircase.</summary>
    public static List<StepDto> StepsOf(IReadOnlyList<SessionPoint> sessions)
    {
        var steps = new List<StepDto>();
        foreach (var s in sessions)
        {
            if (steps.Count > 0 && steps[^1].WeightKg == s.TopWeightKg)
                steps[^1] = steps[^1] with { To = s.Date, Sessions = steps[^1].Sessions + 1 };
            else
            {
                if (steps.Count > 0) steps[^1] = steps[^1] with { To = s.Date };
                steps.Add(new(s.Date, s.Date, s.TopWeightKg, 1));
            }
        }
        return steps;
    }

    public async Task<ExerciseDto> CreateAsync(Guid userId, CreateExerciseRequest r, CancellationToken ct)
    {
        var result = await AddAsync(userId, r, evenIfSimilar: true, ct);
        return result.Added ? result.Exercise : throw new ConflictException(result.Message);
    }

    /// <summary>
    /// A machine of this person's gym, for them alone, as when they log a name nobody knows. Open to everyone.
    /// One the list already has under this very name is returned as it is.
    /// </summary>
    public async Task<ExerciseDto> AddOwnAsync(Guid userId, OwnExerciseRequest r, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var name = r.Name.Trim();
        if (context.Matcher.Search(name).FirstOrDefault() is { Score: >= 1 } match) return context.ToDto(match.Exercise);

        var exercise = new Exercise
        {
            OwnerId = userId, NameEn = name, NameFr = name, Muscle = r.Muscle, Equipment = r.Equipment,
            RepMin = 8, RepMax = 12, StepKg = UsualStep(r.Equipment)
        };
        exercises.Add(exercise);
        await unitOfWork.SaveChangesAsync(ct);
        return context.ToDto(exercise);
    }

    /// <summary>Adds an exercise or a machine for everybody, unless the list already has it under one of its names. Only for admins.</summary>
    /// <param name="evenIfSimilar">The admin said that it is not the one it looks like. The very same name is still refused: nobody could tell the two apart.</param>
    public async Task<AddedExerciseDto> AddAsync(Guid userId, CreateExerciseRequest r, bool evenIfSimilar, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        RequireAdmin(context);
        var repMin = r.RepMin ?? Math.Min(8, r.RepMax ?? 8);
        var repMax = r.RepMax ?? Math.Max(12, repMin);
        CheckRange(repMin, repMax);
        var library = FromLibrary(r.LibraryId);

        var name = r.Name.Trim();
        var other = r.OtherName?.Trim() ?? name;
        var aliases = Words(r.Aliases ?? []).Where(a => !Same(a, name) && !Same(a, other)).ToArray();
        // One that logging made for this admin alone, under this name: it becomes everybody's, with its history.
        var mine = context.Matcher.Search(name).Where(m => m.Score >= 1).Select(m => m.Exercise).FirstOrDefault(e => e.OwnerId is not null);
        foreach (var said in new[] { name, other }.Distinct().Concat(aliases))
        {
            if (context.Matcher.Search(said).FirstOrDefault(m => m.Exercise != mine) is not { } match || match.Score < (evenIfSimilar ? 1 : ExerciseMatcher.Confident)) continue;
            var known = match.Exercise.Name(Current);
            return new(false, context.ToDto(match.Exercise), match.Score >= 1
                ? T($"\"{said}\" is already in the list: {known}. Nothing was added.", $"« {said} » est déjà dans la liste : {known}. Rien n'a été ajouté.")
                : T($"\"{said}\" looks like {known}, which is already in the list. Nothing was added.", $"« {said} » ressemble à {known}, déjà dans la liste. Rien n'a été ajouté."),
                SimilarTo(context, name, match.Exercise.Id));
        }

        var exercise = mine ?? new Exercise();
        (exercise.OwnerId, exercise.Owner) = (null, null);
        (exercise.NameEn, exercise.NameFr) = Current == French ? (other, name) : (name, other);
        (exercise.Muscle, exercise.SecondaryMuscles, exercise.Equipment) = (r.Muscle, Helpers(r.SecondaryMuscles ?? [], r.Muscle), r.Equipment);
        (exercise.RepMin, exercise.RepMax, exercise.StepKg) = (repMin, repMax, r.StepKg ?? UsualStep(r.Equipment));
        exercise.Aliases = aliases;
        exercise.LibraryId = library?.Id;
        exercise.HowToEn = Steps(r.HowToEn) ?? library?.En ?? [];
        exercise.HowToFr = Steps(r.HowToFr) ?? library?.Fr ?? [];
        var similar = SimilarTo(context, name, exercise.Id);
        if (mine is null) exercises.Add(exercise);
        // How the seat is set is this person's business alone.
        if (!string.IsNullOrWhiteSpace(r.Note)) Settings(context, exercise.Id).Note = r.Note.Trim();
        await unitOfWork.SaveChangesAsync(ct);
        var muscle = WorkoutService.MuscleName(exercise.Muscle);
        return new(true, (await loader.LoadAsync(userId, ct, exercise.Id)).ToDto(exercise),
            T($"{name} is in everybody's list now ({muscle}).", $"{name} est maintenant dans la liste de tout le monde ({muscle})."), similar);
    }

    public async Task<ExerciseDto> UpdateAsync(Guid userId, Guid id, UpdateExerciseRequest r, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct, id);
        var exercise = context.Require(id);
        if (r.ChangesExercise)
        {
            if (exercise.IsShared) RequireAdmin(context);
            else if (exercise.OwnerId is null)
                throw new ValidationException("name", T(
                    "Only an added exercise can change its name, muscles, equipment or instructions.",
                    "Seul un exercice ajouté peut changer de nom, de muscles, de matériel ou d'explications."));

            var library = FromLibrary(r.LibraryId);
            if (r.Name?.Trim() is { } name)
            {
                // One that never had two names keeps a single one.
                var single = r.OtherName is null && exercise.NameEn == exercise.NameFr;
                if (single || Current == French) exercise.NameFr = name;
                if (single || Current != French) exercise.NameEn = name;
            }
            if (r.OtherName?.Trim() is { } other)
            {
                if (Current == French) exercise.NameEn = other;
                else exercise.NameFr = other;
            }
            exercise.Muscle = r.Muscle ?? exercise.Muscle;
            exercise.SecondaryMuscles = Helpers(r.SecondaryMuscles ?? exercise.SecondaryMuscles, exercise.Muscle);
            exercise.Equipment = r.Equipment ?? exercise.Equipment;
            exercise.LibraryId = library?.Id ?? exercise.LibraryId;
            exercise.HowToEn = Steps(r.HowToEn) ?? library?.En ?? exercise.HowToEn;
            exercise.HowToFr = Steps(r.HowToFr) ?? library?.Fr ?? exercise.HowToFr;
        }

        var s = Settings(context, id);
        s.RepMin = r.RepMin ?? s.RepMin;
        s.RepMax = r.RepMax ?? s.RepMax;
        s.StepKg = r.StepKg ?? s.StepKg;
        s.ReviewDays = r.ReviewDays ?? s.ReviewDays;
        s.Muted = r.Muted ?? s.Muted;
        if (r.Note is not null) s.Note = string.IsNullOrWhiteSpace(r.Note) ? null : r.Note.Trim();
        if (r.Aliases is not null) s.Aliases = [.. Words(r.Aliases)];
        s.UpdatedAt = DateTime.UtcNow;
        CheckRange(s.RepMin ?? exercise.RepMin, s.RepMax ?? exercise.RepMax);

        await unitOfWork.SaveChangesAsync(ct);
        return (await loader.LoadAsync(userId, ct, id)).ToDto(exercise);
    }

    /// <summary>Hides the reminder for a few days; 0 brings it back.</summary>
    public async Task SnoozeAsync(Guid userId, Guid id, int days, CancellationToken ct)
    {
        if (days is < 0 or > 90) throw new ValidationException("days", T("Between 0 and 90 days.", "Entre 0 et 90 jours."));
        var context = await loader.LoadAsync(userId, ct, id);
        context.Require(id);
        Settings(context, id).SnoozedUntil = days == 0 ? null : context.Today.AddDays(days);
        await unitOfWork.SaveChangesAsync(ct);
    }

    /// <summary>Moves the history of a custom exercise into another one, and remembers its name as an alias.</summary>
    public async Task<ExerciseDto> MergeAsync(Guid userId, Guid id, Guid intoId, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var from = context.Require(id);
        var into = context.Require(intoId);
        if (from.OwnerId is null || id == intoId)
            throw new ValidationException("intoId", T("Only an exercise you created can be merged into another.", "Seul un exercice que vous avez créé peut être fusionné dans un autre."));

        foreach (var workout in await workouts.ListContainingAsync(userId, id, ct))
        {
            var entry = workout.Exercises.First(e => e.ExerciseId == id);
            var target = workout.Exercises.FirstOrDefault(e => e.ExerciseId == intoId);
            if (target is null)
            {
                entry.ExerciseId = intoId;
                entry.Exercise = into;
                continue;
            }
            foreach (var s in entry.Sets.OrderBy(s => s.Position))
                target.Sets.Add(new WorkoutSet
                {
                    WorkoutExerciseId = target.Id, Position = target.Sets.Count,
                    WeightKg = s.WeightKg, Reps = s.Reps, Rpe = s.Rpe, IsWarmup = s.IsWarmup, IsAssumed = s.IsAssumed
                });
            workout.Exercises.Remove(entry);
        }

        foreach (var day in context.Schedule?.Plan.Days ?? [])
            foreach (var planned in day.Exercises.Where(e => e.ExerciseId == id).ToList())
                if (day.Exercises.Any(e => e.ExerciseId == intoId)) day.Exercises.Remove(planned);
                else (planned.ExerciseId, planned.Exercise) = (intoId, into);

        var settings = Settings(context, intoId);
        settings.Aliases = [.. settings.Aliases.Append(from.NameEn).Concat(context.Settings(id)?.Aliases ?? []).Distinct(StringComparer.OrdinalIgnoreCase)];
        // First move the sets, then drop the empty exercise: the database forbids deleting one still in use.
        await unitOfWork.SaveChangesAsync(ct);
        if (context.Settings(id) is { } old) exercises.Remove(old);
        exercises.Remove(from);
        await unitOfWork.SaveChangesAsync(ct);
        return (await loader.LoadAsync(userId, ct, intoId)).ToDto(into);
    }

    /// <summary>Takes back an added exercise nobody has logged or planned yet: an admin those for everybody, anyone their own.</summary>
    public async Task RemoveAsync(Guid userId, Guid id, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct, id);
        var exercise = RequireOwn(context, id);
        if (await exercises.IsUsedAsync(id, ct))
            throw new ConflictException(T(
                $"{exercise.Name(Current)} is in somebody's training log or plan, so it stays.",
                $"{exercise.Name(Current)} figure dans un journal ou un planning d'entraînement : il reste."));
        exercises.Remove(exercise);
        await unitOfWork.SaveChangesAsync(ct);
    }

    public async Task<byte[]> GetPictureAsync(Guid userId, Guid id, CancellationToken ct)
    {
        (await loader.LoadAsync(userId, ct, id)).Require(id);
        return (await exercises.GetPictureAsync(id, ct))?.File ?? throw new NotFoundException(T("There is no photo.", "Il n'y a pas de photo."));
    }

    /// <summary>Takes the place of the photo before. Only the PNG the app makes is taken, so that nothing else about the original gets out.</summary>
    public async Task<ExerciseDto> KeepPictureAsync(Guid userId, Guid id, Stream body, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct, id);
        var exercise = RequireShared(context, id);
        using var read = new MemoryStream();
        var part = new byte[81920];
        for (int n; (n = await body.ReadAsync(part, ct)) > 0;)
        {
            if (read.Length + n > MaxPictureBytes) throw new ValidationException("file", T("The photo is larger than 2 MB.", "La photo dépasse 2 Mo."));
            read.Write(part, 0, n);
        }
        var file = read.ToArray();
        if (!IsPng(file)) throw new ValidationException("file", T("This is not a PNG picture.", "Ce n'est pas une image PNG."));

        return await KeepAsync(context, exercise, file, null, ct);
    }

    /// <summary>Freely licensed photos of an exercise or a machine, with a small copy of each to look at.</summary>
    public async Task<IReadOnlyList<(FreePhoto Photo, byte[] Preview)>> SearchPhotosAsync(Guid userId, string words, int take, CancellationToken ct)
    {
        RequireAdmin(await loader.LoadAsync(userId, ct));
        if (string.IsNullOrWhiteSpace(words) || words.Length > 100) throw new ValidationException("words", T("Give a few words.", "Donnez quelques mots."));
        // Some previews fail, so a few more are asked for than needed.
        var found = (await photos.SearchAsync(words, ct)).Take(take + 2).ToList();
        var previews = await Task.WhenAll(found.Select(p => photos.PreviewAsync(p.Id, ct)));
        return [.. found.Zip(previews).Where(x => x.Second is { } file && (IsPng(file) || IsJpeg(file))).Take(take).Select(x => (x.First, x.Second!))];
    }

    /// <summary>Gives a shared exercise one of those photos, with the name of its author.</summary>
    public async Task<ExerciseDto> UsePhotoAsync(Guid userId, Guid id, Guid photoId, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct, id);
        var exercise = RequireShared(context, id);
        if (await photos.GetAsync(photoId, ct) is not { } photo)
            throw new NotFoundException(T("There is no such free photo.", "Cette photo libre n'existe pas."));
        if (await photos.PreviewAsync(photoId, ct) is not { } file || !(IsPng(file) || IsJpeg(file)))
            throw new ConflictException(T("This photo cannot be fetched right now. Try another one.", "Cette photo ne peut pas être récupérée pour le moment. Essayez-en une autre."));
        return await KeepAsync(context, exercise, file, photo, ct);
    }

    private async Task<ExerciseDto> KeepAsync(TrainingContext context, Exercise exercise, byte[] file, FreePhoto? from, CancellationToken ct)
    {
        var id = exercise.Id;
        (exercise.PictureCredit, exercise.PicturePage) = (from?.Credit is { Length: > 300 } text ? text[..300] : from?.Credit, from?.Page);
        var picture = await exercises.GetPictureAsync(id, ct);
        if (picture is null) exercises.Add(picture = new ExercisePicture { ExerciseId = id });
        picture.File = file;
        picture.UpdatedAt = DateTime.UtcNow;
        exercise.PictureVersion = Convert.ToHexStringLower(SHA256.HashData(file))[..16];
        await unitOfWork.SaveChangesAsync(ct);
        return context.ToDto(exercise);
    }

    public async Task<ExerciseDto> DropPictureAsync(Guid userId, Guid id, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct, id);
        var exercise = RequireShared(context, id);
        if (await exercises.GetPictureAsync(id, ct) is { } picture) exercises.Remove(picture);
        (exercise.PictureVersion, exercise.PictureCredit, exercise.PicturePage) = (null, null, null);
        await unitOfWork.SaveChangesAsync(ct);
        return context.ToDto(exercise);
    }

    public static bool IsJpeg(byte[] file) => file.AsSpan().StartsWith((ReadOnlySpan<byte>)[0xFF, 0xD8, 0xFF]);

    private static bool IsPng(byte[] file) => file.AsSpan().StartsWith((ReadOnlySpan<byte>)[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

    private void RequireAdmin(TrainingContext context)
    {
        if (!admins.Include(context.User))
            throw new ForbiddenException(T(
                "Only an admin of Palier can add or change exercises for everybody.",
                "Seul un administrateur de Palier peut ajouter ou modifier des exercices pour tout le monde."));
    }

    private Exercise RequireShared(TrainingContext context, Guid id)
    {
        var exercise = context.Require(id);
        RequireAdmin(context);
        return exercise.IsShared ? exercise : throw new ValidationException("id", T(
            "Only an exercise added for everybody can have a photo.", "Seul un exercice ajouté pour tout le monde peut avoir une photo."));
    }

    private Exercise RequireOwn(TrainingContext context, Guid id)
    {
        var exercise = context.Require(id);
        if (exercise.IsShared) RequireAdmin(context);
        else if (exercise.OwnerId is null)
            throw new ValidationException("id", T("Only an added exercise can be removed.", "Seul un exercice ajouté peut être retiré."));
        return exercise;
    }

    private static LibraryExercise? FromLibrary(string? id) => string.IsNullOrWhiteSpace(id) ? null
        : ExerciseLibrary.Find(id) ?? throw new NotFoundException(T($"The library has no exercise {id}.", $"La bibliothèque n'a pas d'exercice {id}."));

    private static string[]? Steps(IReadOnlyList<string>? steps) => steps is null ? null : [.. steps.Select(s => s.Trim()).Where(s => s.Length > 0)];

    private static bool Same(string a, string b) => a.Equals(b, StringComparison.OrdinalIgnoreCase);

    private static void CheckRange(int repMin, int repMax)
    {
        if (repMax < repMin)
            throw new ValidationException("repMax", T("The top of the rep range must be above the bottom.", "Le haut de la fourchette doit dépasser le bas."));
    }

    private static IEnumerable<string> Words(IEnumerable<string> aliases) =>
        aliases.Select(a => a.Trim()).Where(a => a.Length > 0).Distinct(StringComparer.OrdinalIgnoreCase);

    private static Muscle[] Helpers(IEnumerable<Muscle> muscles, Muscle main) => [.. muscles.Where(m => m != main).Distinct()];

    /// <summary>The smallest jump most gyms have, as in the catalogue.</summary>
    private static decimal UsualStep(Equipment equipment) => equipment switch
    {
        Equipment.Machine => 5,
        Equipment.Dumbbell => 2,
        Equipment.Kettlebell => 4,
        _ => 2.5m
    };

    private static List<SimilarExercise> SimilarTo(TrainingContext context, string name, Guid except) =>
        [.. context.Matcher.Search(name).Where(m => m.Exercise.Id != except).Take(4).Select(m => new SimilarExercise(m.Exercise.Id, m.Exercise.Name(Current), m.Score))];

    private UserExercise Settings(TrainingContext context, Guid id)
    {
        if (context.Settings(id) is { } existing) return existing;
        var created = new UserExercise { UserId = context.User.Id, ExerciseId = id };
        exercises.Add(created);
        return created;
    }
}
