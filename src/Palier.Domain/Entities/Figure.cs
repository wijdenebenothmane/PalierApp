using Palier.Domain.Common;

namespace Palier.Domain.Entities;

/// <summary>
/// The 3D figure somebody brought for the guide, as tools/mannequin/own_figure.py writes it. It is for its owner alone:
/// many models may be adapted for oneself but not passed on.
/// </summary>
public class Figure : BaseEntity
{
    public Guid UserId { get; set; }
    public User? User { get; set; }
    public byte[] File { get; set; } = [];
}
