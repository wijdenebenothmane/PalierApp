using Palier.Domain.Entities;
using Palier.Domain.Enums;

namespace Palier.Application.Planning;

/// <summary>
/// Time and calories, estimated from the metabolic equivalents of the Compendium of Physical Activities
/// (kcal = MET x body weight in kg x hours, rests included). An order of magnitude: no formula without a heart rate does better.
/// </summary>
public static class Effort
{
    private const int SecondsPerRep = 3;

    public static int SecondsPerSet(Plan plan, int reps) => reps * (SecondsPerRep + plan.RepPauseSeconds) + plan.RestSeconds;

    public static decimal KcalPerSet(Plan plan, Exercise exercise, int reps) =>
        Math.Round(Met(exercise) * plan.BodyWeightKg * SecondsPerSet(plan, reps) / 3600, 2);

    /// <summary>Lifts that move several large muscles cost more than those that move one.</summary>
    private static decimal Met(Exercise e) => e switch
    {
        { Muscle: Muscle.Cardio } => 7,
        { Equipment: Equipment.Kettlebell } => 6,
        { Muscle: Muscle.Quads or Muscle.Hamstrings or Muscle.Glutes or Muscle.Back or Muscle.Chest, SecondaryMuscles.Length: > 0 } => 5,
        _ => 3.5m
    };
}
