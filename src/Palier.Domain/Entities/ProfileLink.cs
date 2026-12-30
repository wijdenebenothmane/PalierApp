using Palier.Domain.Common;

namespace Palier.Domain.Entities;

/// <summary>Two people who show each other their training. Asked by one, and only worth something once the other has accepted.</summary>
public class ProfileLink : BaseEntity
{
    public Guid FromId { get; set; }
    public User? From { get; set; }
    public Guid ToId { get; set; }
    public User? To { get; set; }
    public DateTime? AcceptedAt { get; set; }
}
