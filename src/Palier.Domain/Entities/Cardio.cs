using Palier.Domain.Common;

namespace Palier.Domain.Entities;

/// <summary>How long and how hard on a cardio machine. Only the minutes are needed; each machine has some of the others.</summary>
public sealed record CardioEffort
{
    public decimal Minutes { get; init; }
    public decimal? SpeedKmh { get; init; }
    public decimal? InclinePercent { get; init; }
    /// <summary>Resistance, or the damper of a rower.</summary>
    public decimal? Level { get; init; }
    /// <summary>Per minute: turns of the pedals, steps, or strokes.</summary>
    public decimal? Cadence { get; init; }
    public decimal? Watts { get; init; }
    public decimal? DistanceKm { get; init; }
    public decimal? Floors { get; init; }
    public decimal? HeartRate { get; init; }
    /// <summary>What the machine showed. Without it, Palier estimates.</summary>
    public decimal? Kcal { get; init; }
}

/// <summary>One go on a cardio machine. Its id comes from the device, so that sending it twice changes nothing.</summary>
public class CardioEntry : BaseEntity
{
    public Guid UserId { get; set; }
    public User? User { get; set; }
    public DateOnly Date { get; set; }
    /// <summary>One of <c>CardioCatalog</c>.</summary>
    public string Machine { get; set; } = string.Empty;
    public CardioEffort Effort { get; set; } = new();
    public string? Note { get; set; }
    /// <summary>The <see cref="PlanCardio"/> it ticks off. That one may be gone since.</summary>
    public Guid? PlanCardioId { get; set; }
}

/// <summary>Cardio in the fixed week, among the exercises of a day. Dated as they are.</summary>
public class PlanCardio : BaseEntity
{
    public Guid PlanDayId { get; set; }
    public PlanDay? PlanDay { get; set; }
    public string Machine { get; set; } = string.Empty;
    public CardioEffort Effort { get; set; } = new();
    /// <summary>In one sequence with the exercises of the day.</summary>
    public int Position { get; set; }
    public DateOnly From { get; set; }
    public DateOnly? Until { get; set; }

    public bool IsActive(DateOnly date) => From <= date && (Until is null || date < Until);
}
