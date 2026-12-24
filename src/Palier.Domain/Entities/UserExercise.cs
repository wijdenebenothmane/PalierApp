using Palier.Domain.Common;

namespace Palier.Domain.Entities;

/// <summary>What one user changed about an exercise. Null means "use the exercise default".</summary>
public class UserExercise : BaseEntity
{
    public Guid UserId { get; set; }
    public User? User { get; set; }
    public Guid ExerciseId { get; set; }
    public Exercise? Exercise { get; set; }

    public int? RepMin { get; set; }
    public int? RepMax { get; set; }
    public decimal? StepKg { get; set; }
    public int? ReviewDays { get; set; }
    /// <summary>The words this user says for the exercise ("long pull").</summary>
    public string[] Aliases { get; set; } = [];
    /// <summary>Machine settings: seat height, grip...</summary>
    public string? Note { get; set; }
    /// <summary>Never remind about this exercise.</summary>
    public bool Muted { get; set; }
    public DateOnly? SnoozedUntil { get; set; }

    // Last push reminder: one per weight, repeated at most weekly while the weight has not moved.
    public decimal? LastNotifiedWeightKg { get; set; }
    public DateOnly? LastNotifiedOn { get; set; }
}
