using Microsoft.EntityFrameworkCore;
using Palier.Application.Catalog;

namespace Palier.Infrastructure.Persistence;

/// <summary>Brings the shared exercises in the database in line with <see cref="ExerciseCatalog"/>. Never deletes.</summary>
public static class CatalogSeeder
{
    public static async Task SyncAsync(AppDbContext db, CancellationToken ct = default)
    {
        var existing = await db.Exercises.Where(e => e.OwnerId == null).ToDictionaryAsync(e => e.Id, ct);
        foreach (var source in ExerciseCatalog.All)
        {
            if (!existing.TryGetValue(source.Id, out var target))
            {
                db.Exercises.Add(new()
                {
                    Id = source.Id, Slug = source.Slug, NameEn = source.NameEn, NameFr = source.NameFr, Muscle = source.Muscle,
                    SecondaryMuscles = source.SecondaryMuscles, Equipment = source.Equipment, RepMin = source.RepMin,
                    RepMax = source.RepMax, StepKg = source.StepKg, Aliases = source.Aliases
                });
                continue;
            }
            (target.NameEn, target.NameFr, target.Muscle, target.Equipment) = (source.NameEn, source.NameFr, source.Muscle, source.Equipment);
            (target.RepMin, target.RepMax, target.StepKg) = (source.RepMin, source.RepMax, source.StepKg);
            if (!target.Aliases.SequenceEqual(source.Aliases)) target.Aliases = source.Aliases;
            if (!target.SecondaryMuscles.SequenceEqual(source.SecondaryMuscles)) target.SecondaryMuscles = source.SecondaryMuscles;
        }
        await db.SaveChangesAsync(ct);
    }
}
