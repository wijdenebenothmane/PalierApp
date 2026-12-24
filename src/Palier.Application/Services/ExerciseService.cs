using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Parsing;
using Palier.Application.Progression;
using Palier.Domain.Entities;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

public sealed class ExerciseService(
    IExerciseRepository exercises, IWorkoutRepository workouts, IUnitOfWork unitOfWork, TrainingContextLoader loader)
{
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
            StepsOf(sessions), [.. RecordBook.Standing(exercise, sessions)]);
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
        var context = await loader.LoadAsync(userId, ct);
        var name = r.Name.Trim();
        var key = string.Concat(TextNormalizer.NameTokens(name));
        if (context.Matcher.Search(name, 1).FirstOrDefault() is { Score: >= 1 } same)
            throw new ConflictException(T($"This exercise already exists: {same.Exercise.Name(Current)}.", $"Cet exercice existe déjà : {same.Exercise.Name(Current)}."));

        var exercise = new Exercise
        {
            OwnerId = userId, NameEn = name, NameFr = name, Muscle = r.Muscle, Equipment = r.Equipment,
            RepMin = r.RepMin ?? 8, RepMax = Math.Max(r.RepMin ?? 8, r.RepMax ?? 12), StepKg = r.StepKg ?? 2.5m
        };
        exercises.Add(exercise);
        await unitOfWork.SaveChangesAsync(ct);
        return context.ToDto(exercise);
    }

    public async Task<ExerciseDto> UpdateAsync(Guid userId, Guid id, UpdateExerciseRequest r, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct, id);
        var exercise = context.Require(id);
        if (exercise.OwnerId is not null)
        {
            if (r.Name?.Trim() is { } name) exercise.NameEn = exercise.NameFr = name;
            exercise.Muscle = r.Muscle ?? exercise.Muscle;
            exercise.Equipment = r.Equipment ?? exercise.Equipment;
        }

        var s = Settings(context, id);
        s.RepMin = r.RepMin ?? s.RepMin;
        s.RepMax = r.RepMax ?? s.RepMax;
        s.StepKg = r.StepKg ?? s.StepKg;
        s.ReviewDays = r.ReviewDays ?? s.ReviewDays;
        s.Muted = r.Muted ?? s.Muted;
        if (r.Note is not null) s.Note = string.IsNullOrWhiteSpace(r.Note) ? null : r.Note.Trim();
        if (r.Aliases is not null) s.Aliases = [.. r.Aliases.Select(a => a.Trim()).Where(a => a.Length > 0).Distinct(StringComparer.OrdinalIgnoreCase)];
        s.UpdatedAt = DateTime.UtcNow;
        if ((s.RepMax ?? exercise.RepMax) < (s.RepMin ?? exercise.RepMin))
            throw new ValidationException("repMax", T("The top of the rep range must be above the bottom.", "Le haut de la fourchette doit dépasser le bas."));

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

        var settings = Settings(context, intoId);
        settings.Aliases = [.. settings.Aliases.Append(from.NameEn).Concat(context.Settings(id)?.Aliases ?? []).Distinct(StringComparer.OrdinalIgnoreCase)];
        // First move the sets, then drop the empty exercise: the database forbids deleting one still in use.
        await unitOfWork.SaveChangesAsync(ct);
        if (context.Settings(id) is { } old) exercises.Remove(old);
        exercises.Remove(from);
        await unitOfWork.SaveChangesAsync(ct);
        return (await loader.LoadAsync(userId, ct, intoId)).ToDto(into);
    }

    private UserExercise Settings(TrainingContext context, Guid id)
    {
        if (context.Settings(id) is { } existing) return existing;
        var created = new UserExercise { UserId = context.User.Id, ExerciseId = id };
        exercises.Add(created);
        return created;
    }
}
