using Palier.Domain.Common;

namespace Palier.Domain.Entities;

/// <summary>The photo an admin gave to an exercise they added. A small PNG or JPEG, apart from the exercise, whose row is read all the time.</summary>
public class ExercisePicture : BaseEntity
{
    public Guid ExerciseId { get; set; }
    public Exercise? Exercise { get; set; }
    public byte[] File { get; set; } = [];
}
