using Palier.Domain.Common;
using Palier.Domain.Enums;

namespace Palier.Domain.Entities;

/// <summary>
/// The fixed week somebody trains by, repeated for months, with weights that climb one step per period.
/// Sessions are worked out from it, never stored: what was done is in the workouts, like everything else.
/// </summary>
public class Plan : BaseEntity
{
    public Guid UserId { get; set; }
    public User? User { get; set; }
    public PlanRoutine Routine { get; set; }
    /// <summary>First day a session can fall on. Weeks still count from its Monday.</summary>
    public DateOnly StartsOn { get; set; }
    public int Weeks { get; set; }
    /// <summary>Weeks at one weight before the next step.</summary>
    public int StepWeeks { get; set; }
    public int Sets { get; set; }
    public int Reps { get; set; }
    public int RestSeconds { get; set; }
    /// <summary>Pause between two reps.</summary>
    public int RepPauseSeconds { get; set; }
    /// <summary>Each set heavier than the one before (8, 10, 12), rather than all the same.</summary>
    public bool Ramp { get; set; }
    public TrainingLevel Level { get; set; }
    /// <summary>What the calories are worked out from.</summary>
    public decimal BodyWeightKg { get; set; }
    /// <summary>The fixed week, days it had before, and sessions made for one date.</summary>
    public List<PlanDay> Days { get; set; } = [];
    /// <summary>Dates that differ from the fixed week.</summary>
    public List<PlanMove> Moves { get; set; } = [];
    public List<PlanSkip> Skips { get; set; } = [];
}

/// <summary>On this one date the user left something of the session out and calls it finished. It was not done, and never counts as done.</summary>
public class PlanSkip : BaseEntity
{
    public Guid PlanId { get; set; }
    public Plan? Plan { get; set; }
    public DateOnly Date { get; set; }
    /// <summary>The <see cref="PlanExercise"/> or <see cref="PlanCardio"/>.</summary>
    public Guid ItemId { get; set; }
}

/// <summary>On this one date the session of another day is done, or none at all.</summary>
public class PlanMove : BaseEntity
{
    public Guid PlanId { get; set; }
    public Plan? Plan { get; set; }
    public DateOnly Date { get; set; }
    /// <summary>Null for a rest day.</summary>
    public Guid? PlanDayId { get; set; }
    public PlanDay? PlanDay { get; set; }
}

public class PlanDay : BaseEntity
{
    public Guid PlanId { get; set; }
    public Plan? Plan { get; set; }
    public DayOfWeek Weekday { get; set; }
    public PlanFocus Focus { get; set; }
    public Muscle[] Muscles { get; set; } = [];
    /// <summary>Those of today and those of before: a change closes one and opens another, so the past stays as it was.</summary>
    public List<PlanExercise> Exercises { get; set; } = [];
    public List<PlanCardio> Cardio { get; set; } = [];
    /// <summary>First day it is in the fixed week. Null: since the plan began.</summary>
    public DateOnly? From { get; set; }
    /// <summary>First day it is no longer in the fixed week.</summary>
    public DateOnly? Until { get; set; }
    /// <summary>Made for one date, which a <see cref="PlanMove"/> gives it. Not part of the fixed week, and its weights do not climb.</summary>
    public bool Own { get; set; }
    /// <summary>The day of the fixed week it took the place of, if any.</summary>
    public Guid? InsteadOfId { get; set; }

    public bool IsActive(DateOnly date) => !Own && (From is null || From <= date) && (Until is null || date < Until);
}

public class PlanExercise : BaseEntity
{
    public Guid PlanDayId { get; set; }
    public PlanDay? PlanDay { get; set; }
    public Guid ExerciseId { get; set; }
    public Exercise? Exercise { get; set; }
    public int Position { get; set; }
    /// <summary>One per set, as they were on <see cref="From"/>. All zero means bodyweight: reps climb instead.</summary>
    public decimal[] WeightsKg { get; set; } = [];
    public int Reps { get; set; }
    /// <summary>Added to every set at each step. Below zero where less is harder: assisted pull-ups.</summary>
    public decimal StepKg { get; set; }
    public DateOnly From { get; set; }
    /// <summary>First day it is no longer in the plan.</summary>
    public DateOnly? Until { get; set; }

    public bool IsActive(DateOnly date) => From <= date && (Until is null || date < Until);
}
