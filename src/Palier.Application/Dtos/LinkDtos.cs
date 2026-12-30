namespace Palier.Application.Dtos;

public sealed record LinkRequest(string Email);

public enum LinkStatus { Linked, Sent, Received }

/// <param name="UserId">The other person. Goes in the header X-Profile to read their training.</param>
/// <param name="Status">Sent: waiting for them. Received: waiting for the caller.</param>
public sealed record LinkDto(Guid Id, Guid UserId, string Name, string Email, LinkStatus Status);
