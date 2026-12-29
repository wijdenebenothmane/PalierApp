using Palier.Application.Dtos;
using Palier.Application.Interfaces;
using Palier.Application.Progression;
using Palier.Domain.Enums;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

/// <summary>The board (what to lift next) and the statistics.</summary>
public sealed class ProgressService(IWorkoutRepository workouts, TrainingContextLoader loader)
{
    private const int HeatmapWeeks = 26;

    public async Task<BoardDto> GetBoardAsync(Guid userId, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        var last = await workouts.GetLastAsync(userId, context.Today, ct);
        var monday = Monday(context.Today);
        var days = context.TrainedExerciseIds.SelectMany(id => context.Sessions(id)).Select(s => s.Date).Concat(context.Cardio.Select(e => e.Date)).Distinct();
        return new(context.Today, Board(context), last is null ? null : WorkoutService.ToDto(last), days.Count(d => d >= monday));
    }

    /// <summary>Most urgent first: earned steps, overdue ones, stalls, then what comes up next.</summary>
    public static List<ProgressionDto> Board(TrainingContext context) =>
        [.. context.TrainedExerciseIds
            .Select(context.Find).OfType<Domain.Entities.Exercise>()
            .Select(e => context.Progression(e)).OfType<ProgressionDto>()
            .OrderBy(p => p.NeedsAttention ? 0 : p.Status == ProgressionStatus.Comeback ? 2 : 1)
            .ThenBy(p => p.NeedsAttention && p.Action != ProgressionAction.AddWeight)
            .ThenBy(p => p.NeedsAttention ? p.DaysSinceLast : 0)
            .ThenBy(p => p.DueOn).ThenBy(p => p.Name)];

    public async Task<StatsDto> GetStatsAsync(Guid userId, int weeks, CancellationToken ct)
    {
        weeks = Math.Clamp(weeks, 4, 52);
        var context = await loader.LoadAsync(userId, ct);
        var thisWeek = Monday(context.Today);

        var all = context.TrainedExerciseIds
            .Select(id => (Exercise: context.Find(id)!, Sessions: context.Sessions(id))).Where(x => x.Exercise is not null).ToList();
        var flat = all.SelectMany(x => x.Sessions.Select(s => (x.Exercise, Session: s))).ToList();
        var byDate = flat.GroupBy(x => x.Session.Date).ToDictionary(g => g.Key, g => g.ToList());

        // A day on the treadmill is a training day too. For the shade of its square, ten minutes weigh as much as a set.
        var cardio = context.Cardio.GroupBy(e => e.Date).ToDictionary(g => g.Key, g => (int)Math.Ceiling(g.Sum(e => e.Effort.Minutes) / 10));
        HashSet<DateOnly> trained = [.. byDate.Keys, .. cardio.Keys];

        var weekList = Enumerable.Range(0, weeks).Select(i => thisWeek.AddDays(-7 * (weeks - 1 - i))).Select(start =>
        {
            var inWeek = byDate.Where(kv => kv.Key >= start && kv.Key < start.AddDays(7)).ToList();
            return new WeekDto(start, trained.Count(d => d >= start && d < start.AddDays(7)), inWeek.Sum(d => d.Value.Sum(x => x.Session.Sets.Count)),
                Math.Round(inWeek.Sum(d => d.Value.Sum(x => x.Session.VolumeKg))));
        }).ToList();

        var climbs = all.SelectMany(x => Climbs(x.Exercise, x.Sessions)).OrderByDescending(c => c.Date).ToList();
        var records = all.SelectMany(x => RecordBook.For(x.Exercise, x.Sessions)).OrderByDescending(r => r.Date).Take(20).ToList();

        return new(context.Today, weekList, Muscles(flat, thisWeek),
            [.. trained.Where(d => d >= thisWeek.AddDays(-7 * (HeatmapWeeks - 1))).Order()
                .Select(d => new DayDto(d, (byDate.GetValueOrDefault(d)?.Sum(x => x.Session.Sets.Count) ?? 0) + cardio.GetValueOrDefault(d)))],
            Streak(trained, thisWeek, context.User.WeeklySessionsGoal), context.User.WeeklySessionsGoal,
            byDate.Count, Math.Round(flat.Sum(x => x.Session.VolumeKg)),
            [.. climbs.Take(30)], climbs.Count(c => c.Date > context.Today.AddDays(-30)), records);
    }

    /// <summary>A direct set counts for 1 on the main muscle and for a half on each helper.</summary>
    private static List<MuscleDto> Muscles(List<(Domain.Entities.Exercise Exercise, SessionPoint Session)> flat, DateOnly thisWeek)
    {
        var now = new Dictionary<Muscle, decimal>();
        var before = new Dictionary<Muscle, decimal>();
        foreach (var (exercise, session) in flat.Where(x => x.Session.Date >= thisWeek.AddDays(-28)))
        {
            var target = session.Date >= thisWeek ? now : before;
            target[exercise.Muscle] = target.GetValueOrDefault(exercise.Muscle) + session.Sets.Count;
            foreach (var helper in exercise.SecondaryMuscles)
                target[helper] = target.GetValueOrDefault(helper) + session.Sets.Count * 0.5m;
        }
        return [.. Enum.GetValues<Muscle>().Where(m => m != Muscle.Cardio)
            .Select(m => new MuscleDto(m, now.GetValueOrDefault(m), Math.Round(before.GetValueOrDefault(m) / 4, 1)))];
    }

    /// <summary>Each time the working weight beats everything before it.</summary>
    private static IEnumerable<ClimbDto> Climbs(Domain.Entities.Exercise exercise, IReadOnlyList<SessionPoint> sessions)
    {
        for (var (i, best) = (1, sessions[0].TopWeightKg); i < sessions.Count; i++)
        {
            if (sessions[i].TopWeightKg <= best) continue;
            yield return new(sessions[i].Date, exercise.Id, exercise.Name(Current), best, sessions[i].TopWeightKg);
            best = sessions[i].TopWeightKg;
        }
    }

    /// <summary>Weeks in a row that met the session goal. The current week only counts once it is met.</summary>
    private static int Streak(HashSet<DateOnly> days, DateOnly thisWeek, int goal)
    {
        bool Met(DateOnly start) => Enumerable.Range(0, 7).Count(i => days.Contains(start.AddDays(i))) >= goal;
        var streak = Met(thisWeek) ? 1 : 0;
        for (var week = thisWeek.AddDays(-7); Met(week); week = week.AddDays(-7)) streak++;
        return streak;
    }

    private static DateOnly Monday(DateOnly date) => date.AddDays(-(((int)date.DayOfWeek + 6) % 7));
}
