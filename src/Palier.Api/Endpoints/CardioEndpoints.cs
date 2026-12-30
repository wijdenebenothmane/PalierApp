using Palier.Api.Extensions;
using Palier.Application.Dtos;
using Palier.Application.Interfaces;
using Palier.Application.Services;

namespace Palier.Api.Endpoints;

public static class CardioEndpoints
{
    public static void MapCardioEndpoints(this IEndpointRouteBuilder app)
    {
        var cardio = app.MapGroup("/api/cardio").WithTags("Cardio").RequireAuthorization();
        cardio.MapGet("/", (CardioService s, ICurrentUser u, CancellationToken ct) => s.ListAsync(u.RequireId(), ct)).Viewable();
        cardio.MapPut("/{id:guid}", (Guid id, SaveCardioRequest r, CardioService s, ICurrentUser u, CancellationToken ct) => s.SaveAsync(u.RequireId(), id, r, ct))
            .Validate<SaveCardioRequest>().WithSummary("Adds or replaces one. The device chooses the id.");
        cardio.MapDelete("/{id:guid}", async (Guid id, CardioService s, ICurrentUser u, CancellationToken ct) =>
        {
            await s.DeleteAsync(u.RequireId(), id, ct);
            return Results.NoContent();
        });
    }
}
