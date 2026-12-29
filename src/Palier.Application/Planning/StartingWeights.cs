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
        ["leg-press-calf-raise"] = .9m, ["smith-calf-raise"] = .5m, ["machine-crunch"] = .3m, ["cable-woodchop"] = .12m, ["pallof-press"] = .12m,
        ["smith-narrow-row"] = .38m, ["smith-underhand-row"] = .4m, ["smith-one-arm-row"] = .18m, ["smith-shrug"] = .5m, ["smith-back-shrug"] = .4m, ["assisted-chin-up"] = .35m,
        ["assisted-close-grip-pull-up"] = .38m, ["machine-pulldown"] = .45m, ["machine-underhand-pulldown"] = .43m, ["one-arm-machine-pulldown"] = .2m, ["machine-wide-row"] = .35m, ["machine-underhand-row"] = .38m,
        ["one-arm-machine-row"] = .18m, ["one-arm-machine-high-row"] = .18m, ["t-bar-underhand-row"] = .32m, ["machine-pullover"] = .3m, ["gripless-shrug"] = .45m, ["machine-back-extension"] = .4m,
        ["rope-pulldown"] = .4m, ["behind-neck-pulldown"] = .38m, ["cross-cable-pulldown"] = .18m, ["rope-straight-arm-pulldown"] = .18m, ["incline-cable-pullover"] = .18m, ["lying-cable-pullover"] = .18m,
        ["rope-cable-row"] = .4m, ["cable-floor-row"] = .35m, ["kneeling-cable-high-row"] = .35m, ["one-arm-kneeling-cable-row"] = .15m, ["incline-cable-row"] = .3m, ["one-arm-bent-cable-row"] = .15m,
        ["cable-squat-row"] = .2m, ["cable-twist-row"] = .15m, ["kayak-cable-row"] = .2m, ["cable-shrug"] = .4m, ["smith-reverse-grip-press"] = .35m, ["smith-incline-reverse-grip-press"] = .3m,
        ["smith-decline-reverse-grip-press"] = .35m, ["smith-wide-grip-press"] = .38m, ["smith-wide-decline-press"] = .38m, ["assisted-dip"] = .4m, ["decline-chest-press"] = .42m, ["inner-chest-press"] = .3m,
        ["standing-chest-press"] = .3m, ["cable-bench-press"] = .15m, ["cable-incline-press"] = .12m, ["cable-decline-press"] = .15m, ["one-arm-cable-press"] = .12m, ["seated-cable-press"] = .14m,
        ["lying-cable-fly"] = .07m, ["decline-cable-fly"] = .08m, ["one-arm-cable-fly"] = .07m, ["smith-rear-delt-row"] = .25m, ["smith-upright-row"] = .25m, ["smith-behind-neck-press"] = .25m,
        ["smith-standing-press"] = .26m, ["smith-incline-shoulder-raise"] = .3m, ["machine-neutral-shoulder-press"] = .3m, ["one-arm-machine-shoulder-press"] = .13m, ["cable-rear-delt-row"] = .25m, ["bent-over-cable-lateral-raise"] = .04m,
        ["seated-cable-rear-raise"] = .04m, ["lying-cable-reverse-fly"] = .05m, ["cable-internal-rotation"] = .05m, ["smith-curl"] = .25m, ["hammer-preacher-curl"] = .2m, ["cable-close-grip-curl"] = .2m,
        ["one-arm-cable-curl"] = .09m, ["cable-drag-curl"] = .17m, ["seated-cable-curl"] = .18m, ["squatting-cable-curl"] = .15m, ["cable-concentration-curl"] = .08m, ["cable-preacher-curl"] = .18m,
        ["pulldown-curl"] = .18m, ["incline-cable-curl"] = .08m, ["lying-cable-curl"] = .17m, ["smith-decline-close-grip-press"] = .33m, ["smith-incline-triceps-extension"] = .22m, ["assisted-triceps-dip"] = .42m,
        ["v-bar-pushdown"] = .25m, ["reverse-grip-pushdown"] = .18m, ["cable-triceps-kickback"] = .05m, ["cable-rear-drive"] = .06m, ["kneeling-cable-triceps-extension"] = .18m, ["incline-cable-triceps-extension"] = .17m,
        ["lying-cable-triceps-extension"] = .18m, ["one-arm-overhead-cable-extension"] = .07m, ["smith-wrist-curl"] = .22m, ["smith-behind-back-wrist-curl"] = .25m, ["reverse-preacher-curl"] = .13m, ["cable-reverse-curl"] = .14m,
        ["reverse-cable-preacher-curl"] = .12m, ["cable-wrist-curl"] = .15m, ["cable-reverse-wrist-curl"] = .08m, ["cable-behind-back-wrist-curl"] = .18m, ["smith-chair-squat"] = .45m, ["smith-front-squat"] = .42m,
        ["smith-hack-squat"] = .4m, ["smith-bulgarian-split-squat"] = .25m, ["smith-leg-press"] = .5m, ["seated-leg-press"] = .8m, ["narrow-hack-squat"] = .5m, ["wide-leg-press"] = 1.05m,
        ["one-leg-press"] = .45m, ["lying-machine-squat"] = .7m, ["smith-good-morning"] = .28m, ["kneeling-leg-curl"] = .15m, ["assisted-nordic-curl"] = .35m, ["smith-sumo-squat"] = .5m,
        ["smith-deadlift"] = .6m, ["smith-hip-raise"] = .22m, ["machine-deadlift"] = .6m, ["machine-hip-extension"] = .25m, ["cable-deadlift"] = .4m, ["smith-one-leg-calf-raise"] = .25m,
        ["smith-seated-calf-raise"] = .35m, ["smith-toe-raise"] = .25m, ["seated-calf-press"] = .6m, ["donkey-calf-raise"] = .5m, ["hack-calf-raise"] = .6m, ["hack-one-leg-calf-raise"] = .3m,
        ["one-leg-calf-press"] = .4m, ["lying-calf-press"] = .6m, ["cable-calf-raise"] = .35m, ["chest-pad-crunch"] = .3m, ["machine-leg-raise-crunch"] = .2m, ["kneeling-twist"] = .2m,
        ["seated-cable-crunch"] = .25m, ["standing-cable-crunch"] = .25m, ["cable-reverse-crunch"] = .08m, ["cable-side-bend"] = .15m, ["cable-side-crunch"] = .12m, ["cable-twist"] = .12m,
        ["cable-seated-twist"] = .1m, ["low-cable-woodchop"] = .1m, ["dumbbell-sumo-squat"] = .2m, ["machine-rear-kick"] = .25m
    };

    public const decimal Bar = 20;

    /// <summary>Assisted exercises take weight off the body: progress is less of it.</summary>
    private static bool Assisted(Exercise e) => e.Slug?.StartsWith("assisted-", StringComparison.Ordinal) == true;

    public static decimal Step(Exercise e, ProgressionRules rules, bool chosen)
    {
        if (Assisted(e)) return -rules.StepKg;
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
        var kg = Assisted(e) ? bodyWeight * share / strength / forReps : bodyWeight * share * strength * forReps;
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
