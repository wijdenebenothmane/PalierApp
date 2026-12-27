using Palier.Domain.Common;
using Palier.Domain.Enums;

namespace Palier.Domain.Entities;

/// <summary>One training day. Logging twice on the same date adds to the same workout.</summary>
public class Workout : BaseEntity
{
    public Guid UserId { get; set; }
    public User? User { get; set; }
    public DateOnly Date { get; set; }
    public string? Title { get; set; }
    public string? Notes { get; set; }
    public WorkoutSource Source { get; set; }
    public List<WorkoutExercise> Exercises { get; set; } = [];
}

public class WorkoutExercise : BaseEntity
{
    public Guid WorkoutId { get; set; }
    public Workout? Workout { get; set; }
    public Guid ExerciseId { get; set; }
    public Exercise? Exercise { get; set; }
    public int Position { get; set; }
    public string? Note { get; set; }
    public List<WorkoutSet> Sets { get; set; } = [];
}

public class WorkoutSet : BaseEntity
{
    public Guid WorkoutExerciseId { get; set; }
    public WorkoutExercise? WorkoutExercise { get; set; }
    public int Position { get; set; }
    /// <summary>0 for bodyweight. For dumbbells, the weight of one dumbbell.</summary>
    public decimal WeightKg { get; set; }
    public int Reps { get; set; }
    /// <summary>Rate of perceived exertion, 1-10.</summary>
    public decimal? Rpe { get; set; }
    public bool IsWarmup { get; set; }
    /// <summary>Reps or number of sets were not said: Palier filled them in and they need confirming.</summary>
    public bool IsAssumed { get; set; }
    /// <summary>The set of the plan this one ticks off, from 0. Null when it was logged any other way.</summary>
    public int? PlanSet { get; set; }
}
