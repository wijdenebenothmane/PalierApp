using Palier.Domain.Common;
using Palier.Domain.Enums;

namespace Palier.Domain.Entities;

/// <summary>A movement. Private to one user when it has an owner. Without one everybody has it: from the catalogue, or added by an admin.</summary>
public class Exercise : BaseEntity
{
    public Guid? OwnerId { get; set; }
    public User? Owner { get; set; }
    /// <summary>Stable catalogue id; null for exercises somebody added.</summary>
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

    /// <summary>How to do it, one sentence or two per step. The catalogue has its own guide in the app instead.</summary>
    public string[] HowToEn { get; set; } = [];
    public string[] HowToFr { get; set; } = [];
    /// <summary>The same exercise in ExerciseLibrary, for the link to its animation.</summary>
    public string? LibraryId { get; set; }
    /// <summary>Changes with the <see cref="ExercisePicture"/>. Null without one.</summary>
    public string? PictureVersion { get; set; }
    /// <summary>Who made the photo and under which licence, and where it is from, when it is not the admin's own.</summary>
    public string? PictureCredit { get; set; }
    public string? PicturePage { get; set; }

    /// <summary>Added by an admin for everybody.</summary>
    public bool IsShared => OwnerId is null && Slug is null;

    public string Name(string language) => language == "fr" ? NameFr : NameEn;
}
