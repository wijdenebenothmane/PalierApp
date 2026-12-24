using Palier.Domain.Common;
using Palier.Domain.Enums;

namespace Palier.Domain.Entities;

/// <summary>A movement. Shared catalogue entry when OwnerId is null, otherwise private to one user.</summary>
public class Exercise : BaseEntity
{
    public Guid? OwnerId { get; set; }
    public User? Owner { get; set; }
    /// <summary>Stable catalogue id; null for custom exercises.</summary>
    public string? Slug { get; set; }
    public string NameEn { get; set; } = string.Empty;
    public string NameFr { get; set; } = string.Empty;
    public Muscle Muscle { get; set; }
    public Muscle[] SecondaryMuscles { get; set; } = [];
    public Equipment Equipment { get; set; }
    public int RepMin { get; set; } = 8;
    public int RepMax { get; set; } = 12;
    /// <summary>Smallest jump that makes sense on this equipment, in kg.</summary>
    public decimal StepKg { get; set; } = 2.5m;
    public string[] Aliases { get; set; } = [];

    public string Name(string language) => language == "fr" ? NameFr : NameEn;
}
