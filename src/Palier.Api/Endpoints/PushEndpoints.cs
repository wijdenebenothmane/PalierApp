using System.Security.Cryptography;
using System.Text;
using Palier.Api.Extensions;
using Palier.Application.Dtos;
using Palier.Application.Interfaces;
using Palier.Application.Services;

namespace Palier.Api.Endpoints;

public static class PushEndpoints
{
    public static void MapPushEndpoints(this IEndpointRouteBuilder app)
    {
        var push = app.MapGroup("/api/push").WithTags("Notifications").RequireAuthorization();
        push.MapGet("/key", (IPushSender sender) => new PushKeyDto(sender.PublicKey is not null, sender.PublicKey));
        push.MapPost("/subscribe", async (PushSubscriptionRequest r, ReminderService s, ICurrentUser u, CancellationToken ct) =>
        {
            await s.SubscribeAsync(u.RequireId(), r, ct);
            return Results.NoContent();
        }).Validate<PushSubscriptionRequest>();
        push.MapPost("/unsubscribe", async (PushUnsubscribeRequest r, ReminderService s, ICurrentUser u, CancellationToken ct) =>
        {
            await s.UnsubscribeAsync(u.RequireId(), r.Endpoint, ct);
            return Results.NoContent();
        });
        push.MapPost("/test", async (ReminderService s, ICurrentUser u, CancellationToken ct) => new { delivered = await s.SendTestAsync(u.RequireId(), ct) });

        app.MapPost("/api/jobs/reminders", async (HttpRequest request, IConfiguration configuration, ReminderService s, CancellationToken ct) =>
        {
            var expected = configuration["Jobs:Key"];
            if (string.IsNullOrWhiteSpace(expected)) return Results.NotFound();
            var given = request.Headers["X-Job-Key"].ToString();
            return CryptographicOperations.FixedTimeEquals(Encoding.UTF8.GetBytes(given), Encoding.UTF8.GetBytes(expected))
                ? Results.Ok(await s.RunAsync(ct))
                : Results.Unauthorized();
        }).WithTags("Notifications").WithSummary("Runs the reminders now. Called by a scheduler with the X-Job-Key header.");
    }
}
