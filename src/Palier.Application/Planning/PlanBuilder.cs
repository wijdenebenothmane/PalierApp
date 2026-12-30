using Palier.Domain.Entities;
using Palier.Domain.Enums;

namespace Palier.Application.Planning;

/// <summary>Shares the exercises somebody can do out over their week.</summary>
public static class PlanBuilder
{
    /// <summary>Who gets a second and a third exercise first.</summary>
    private static readonly Muscle[] BySize =
        [Muscle.Chest, Muscle.Back, Muscle.Quads, Muscle.Shoulders, Muscle.Hamstrings, Muscle.Biceps, Muscle.Triceps, Muscle.Glutes, Muscle.Abs, Muscle.Calves, Muscle.Forearms, Muscle.Cardio];

    /// <summary>What a session of that name works. The apps have the same list in <c>core/plan</c>.</summary>
    public static Muscle[] Muscles(PlanFocus focus) => focus switch
    {
        PlanFocus.Push => [Muscle.Chest, Muscle.Shoulders, Muscle.Triceps],
        PlanFocus.Pull => [Muscle.Back, Muscle.Biceps, Muscle.Forearms],
        PlanFocus.Legs or PlanFocus.Lower => [Muscle.Quads, Muscle.Hamstrings, Muscle.Glutes, Muscle.Calves],
        PlanFocus.Upper => [Muscle.Chest, Muscle.Back, Muscle.Shoulders, Muscle.Biceps, Muscle.Triceps],
        PlanFocus.FullBody => [Muscle.Quads, Muscle.Chest, Muscle.Back, Muscle.Hamstrings, Muscle.Shoulders, Muscle.Abs],
        PlanFocus.Chest => [Muscle.Chest],
        PlanFocus.Back => [Muscle.Back],
        PlanFocus.Shoulders => [Muscle.Shoulders],
        PlanFocus.Arms => [Muscle.Biceps, Muscle.Triceps],
        PlanFocus.LegsAbs => [Muscle.Quads, Muscle.Hamstrings, Muscle.Glutes, Muscle.Calves, Muscle.Abs],
        _ => []
    };

    /// <summary>The name that fits these muscles closest: it covers them all, and at least half of what it stands for is there.</summary>
    public static PlanFocus Name(IReadOnlyCollection<Muscle> worked) => worked.Count == 0 ? PlanFocus.Custom
        : Enum.GetValues<PlanFocus>().Where(f => worked.All(Muscles(f).Contains) && worked.Count * 2 >= Muscles(f).Length)
            .OrderBy(f => Muscles(f).Length).DefaultIfEmpty(PlanFocus.Custom).First();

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
