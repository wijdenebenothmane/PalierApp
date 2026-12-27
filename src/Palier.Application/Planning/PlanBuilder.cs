using Palier.Domain.Entities;
using Palier.Domain.Enums;

namespace Palier.Application.Planning;

/// <summary>Shares the exercises somebody can do out over their week.</summary>
public static class PlanBuilder
{
    /// <summary>Who gets a second and a third exercise first.</summary>
    private static readonly Muscle[] BySize =
        [Muscle.Chest, Muscle.Back, Muscle.Quads, Muscle.Shoulders, Muscle.Hamstrings, Muscle.Biceps, Muscle.Triceps, Muscle.Glutes, Muscle.Abs, Muscle.Calves, Muscle.Forearms, Muscle.Cardio];

    /// <param name="chosen">What the gym has and the user wants, favourites first.</param>
    /// <returns>One list per day, in the order to do them.</returns>
    public static List<List<Exercise>> Share(IReadOnlyList<Muscle[]> days, IReadOnlyList<Exercise> chosen, int setsPerExercise)
    {
        // A second chest day goes on where the first one stopped, so that everything chosen gets its turn.
        var next = new Dictionary<Muscle, int>();
        return [.. days.Select(muscles =>
        {
            var pool = muscles.Distinct().ToDictionary(m => m, m => chosen.Where(e => e.Muscle == m).ToList());
            var quota = Quota([.. pool.Keys], m => pool[m].Count, setsPerExercise);
            return pool.Keys.SelectMany(m =>
            {
                var from = next.GetValueOrDefault(m);
                next[m] = from + quota[m];
                return Enumerable.Range(from, quota[m]).Select(i => pool[m][i % pool[m].Count])
                    // Big lifts while fresh.
                    .OrderByDescending(e => e.SecondaryMuscles.Length > 0);
            }).ToList();
        })];
    }

    private static Dictionary<Muscle, int> Quota(Muscle[] muscles, Func<Muscle, int> available, int setsPerExercise)
    {
        // About an hour: fewer exercises when each one has many sets.
        var total = Math.Max(muscles.Length, (muscles.Length == 1 ? 5 : 6) - (setsPerExercise >= 5 ? 1 : 0));
        var quota = muscles.ToDictionary(m => m, _ => 0);
        for (var left = total; left > 0;)
        {
            var open = BySize.Where(m => quota.ContainsKey(m) && quota[m] < available(m)).ToList();
            if (open.Count == 0) break;
            foreach (var m in open.Take(left)) { quota[m]++; left--; }
        }
        return quota;
    }
}
