using Palier.Api.Extensions;
using Palier.Application.Dtos;
using Palier.Application.Interfaces;
using Palier.Application.Services;

namespace Palier.Api.Endpoints;

public static class LinkEndpoints
{
    public static void MapLinkEndpoints(this IEndpointRouteBuilder app)
    {
        var links = app.MapGroup("/api/links").WithTags("Links").RequireAuthorization();
        links.MapGet("/", (LinkService s, ICurrentUser u, CancellationToken ct) => s.ListAsync(u.RequireId(), ct))
            .WithSummary("The accounts linked to this one, and the requests waiting on either side.");
        links.MapPost("/", (LinkRequest r, LinkService s, ICurrentUser u, CancellationToken ct) => s.AskAsync(u.RequireId(), r, ct))
            .Validate<LinkRequest>().RequireRateLimiting(HostExtensions.AuthPolicy).WithSummary("Asks somebody to link their account. They have to accept.");
        links.MapPost("/{id:guid}/accept", (Guid id, LinkService s, ICurrentUser u, CancellationToken ct) => s.AcceptAsync(u.RequireId(), id, ct));
        links.MapDelete("/{id:guid}", async (Guid id, LinkService s, ICurrentUser u, CancellationToken ct) =>
        {
            await s.RemoveAsync(u.RequireId(), id, ct);
            return Results.NoContent();
        }).WithSummary("Refuses, takes back or ends a link.");
    }
}
