using Palier.Domain.Common;

namespace Palier.Domain.Entities;

/// <summary>A browser that accepted Web Push.</summary>
public class PushSubscription : BaseEntity
{
    public Guid UserId { get; set; }
    public User? User { get; set; }
    public string Endpoint { get; set; } = string.Empty;
    public string P256dh { get; set; } = string.Empty;
    public string Auth { get; set; } = string.Empty;
}
