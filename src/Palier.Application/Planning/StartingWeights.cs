using Palier.Application.Progression;
using Palier.Domain.Entities;
using Palier.Domain.Enums;

namespace Palier.Application.Planning;

/// <summary>
/// A first guess for somebody who never logged the exercise, meant to be too light rather than too heavy: a share of their body weight.
/// The user corrects it before the plan starts.
/// </summary>
public static class StartingWeights
{
    /// <summary>For the last set of ten or so, as a beginner.</summary>
    private static readonly Dictionary<string, decimal> Shares = new()
    {
        ["lat-pulldown"] = .5m, ["seated-cable-row"] = .45m, ["lat-pullover"] = .2m, ["assisted-pull-up"] = .4m, ["barbell-row"] = .4m,
        ["dumbbell-row"] = .16m, ["t-bar-row"] = .35m, ["machine-row"] = .4m, ["deadlift"] = .75m, ["shrug"] = .18m,
        ["bench-press"] = .45m, ["incline-bench-press"] = .38m, ["dumbbell-bench-press"] = .16m, ["incline-dumbbell-press"] = .14m,
        ["chest-press"] = .4m, ["incline-chest-press"] = .35m, ["pec-deck"] = .35m, ["cable-fly"] = .1m, ["dumbbell-fly"] = .09m,
        ["overhead-press"] = .28m, ["dumbbell-shoulder-press"] = .12m, ["machine-shoulder-press"] = .3m, ["lateral-raise"] = .06m,
        ["cable-lateral-raise"] = .05m, ["face-pull"] = .17m, ["rear-delt-fly"] = .25m, ["upright-row"] = .27m, ["front-raise"] = .06m,
        ["barbell-curl"] = .28m, ["dumbbell-curl"] = .12m, ["hammer-curl"] = .13m, ["incline-curl"] = .11m, ["preacher-curl"] = .2m, ["cable-curl"] = .2m,
        ["triceps-pushdown"] = .22m, ["overhead-triceps-extension"] = .18m, ["skull-crusher"] = .27m, ["close-grip-bench-press"] = .38m, ["triceps-dip-machine"] = .4m,
        ["wrist-curl"] = .08m,
        ["squat"] = .6m, ["front-squat"] = .45m, ["hack-squat"] = .55m, ["smith-squat"] = .55m, ["leg-press"] = 1.1m, ["leg-extension"] = .4m,
        ["bulgarian-split-squat"] = .1m, ["lunge"] = .1m, ["goblet-squat"] = .18m,
        ["romanian-deadlift"] = .5m, ["lying-leg-curl"] = .3m, ["seated-leg-curl"] = .35m, ["hip-thrust"] = .7m, ["cable-kickback"] = .1m,
        ["hip-abduction"] = .45m, ["hip-adduction"] = .45m, ["kettlebell-swing"] = .18m,
        ["standing-calf-raise"] = .6m, ["seated-calf-raise"] = .35m, ["cable-crunch"] = .3m,
        ["machine-high-row"] = .4m, ["close-grip-pulldown"] = .5m, ["underhand-pulldown"] = .48m, ["neutral-grip-pulldown"] = .5m, ["one-arm-pulldown"] = .2m,
        ["wide-grip-cable-row"] = .4m, ["one-arm-cable-row"] = .2m, ["standing-cable-row"] = .3m, ["smith-row"] = .4m, ["machine-shrug"] = .5m,
        ["smith-bench-press"] = .42m, ["smith-incline-press"] = .35m, ["smith-decline-press"] = .43m, ["mid-cable-fly"] = .1m, ["low-cable-fly"] = .07m, ["incline-cable-fly"] = .07m, ["cable-chest-press"] = .15m,
        ["machine-lateral-raise"] = .2m, ["smith-shoulder-press"] = .28m, ["cable-shoulder-press"] = .1m, ["cable-front-raise"] = .1m, ["cable-rear-delt-fly"] = .05m, ["cable-upright-row"] = .22m, ["cable-external-rotation"] = .04m,
        ["cable-hammer-curl"] = .2m, ["bayesian-curl"] = .08m, ["high-cable-curl"] = .08m,
        ["machine-triceps-extension"] = .22m, ["bar-pushdown"] = .25m, ["one-arm-pushdown"] = .08m, ["smith-close-grip-press"] = .35m,
        ["narrow-leg-press"] = .95m, ["smith-lunge"] = .3m, ["smith-split-squat"] = .3m, ["cable-goblet-squat"] = .3m,
        ["standing-leg-curl"] = .15m, ["smith-romanian-deadlift"] = .45m, ["reverse-hyper"] = .3m, ["smith-hip-thrust"] = .65m, ["cable-pull-through"] = .3m, ["cable-hip-abduction"] = .06m, ["cable-hip-adduction"] = .08m,
        ["leg-press-calf-raise"] = .9m, ["smith-calf-raise"] = .5m, ["machine-crunch"] = .3m, ["cable-woodchop"] = .12m, ["pallof-press"] = .12m
    };

    public const decimal Bar = 20;

    /// <summary>The assisted machine takes weight off the body: progress is less of it.</summary>
    private const string Assisted = "assisted-pull-up";

    public static decimal Step(Exercise e, ProgressionRules rules, bool chosen)
    {
        if (e.Slug == Assisted) return -rules.StepKg;
        // The next pair of dumbbells on most racks.
        return !chosen && e is { Muscle: Muscle.Biceps, Equipment: Equipment.Dumbbell } ? 2 : rules.StepKg;
    }

    public static decimal Suggest(Exercise e, decimal step, TrainingLevel level, decimal bodyWeight, int reps)
    {
        if (e.Equipment == Equipment.Bodyweight) return 0;
        var share = e.Slug is { } slug && Shares.TryGetValue(slug, out var known) ? known : e.Equipment switch
        {
            Equipment.Barbell => .35m, Equipment.Machine => .35m, Equipment.Cable => .2m, Equipment.Kettlebell => .15m, _ => .1m
        };
        var strength = level switch { TrainingLevel.Beginner => 1m, TrainingLevel.Intermediate => 1.4m, _ => 1.8m };
        // Fewer reps allow more weight, about 2.5 % for each one.
        var forReps = 1 + (10 - Math.Clamp(reps, 3, 20)) * 0.025m;
        var kg = e.Slug == Assisted ? bodyWeight * share / strength / forReps : bodyWeight * share * strength * forReps;
        var unit = Math.Abs(step) > 0 ? Math.Abs(step) : 2.5m;
        var rounded = Math.Max(unit, Math.Round(kg / unit) * unit);
        return e.Equipment == Equipment.Barbell ? Math.Max(Bar, rounded) : rounded;
    }

    /// <summary>8, 10, 12 up to the working weight, or the same one every set.</summary>
    public static decimal[] Sets(Exercise e, decimal working, decimal step, int sets, bool ramp)
    {
        if (!ramp || working == 0) return [.. Enumerable.Repeat(working, sets)];
        var least = Math.Min(working, e.Equipment == Equipment.Barbell ? Bar : Math.Abs(step));
        return [.. Enumerable.Range(0, sets).Select(i => Math.Max(least, working - step * (sets - 1 - i)))];
    }
}
