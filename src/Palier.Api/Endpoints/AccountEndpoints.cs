using Palier.Api.Extensions;
using Palier.Application.Dtos;
using Palier.Application.Interfaces;
using Palier.Application.Services;

namespace Palier.Api.Endpoints;

public static class AccountEndpoints
{
    public static void MapAccountEndpoints(this IEndpointRouteBuilder app)
    {
        var auth = app.MapGroup("/api/auth").WithTags("Account").RequireRateLimiting(HostExtensions.AuthPolicy);

        auth.MapPost("/register", (RegisterRequest r, AccountService s, CancellationToken ct) => s.RegisterAsync(r, ct)).Validate<RegisterRequest>();
        auth.MapPost("/login", (LoginRequest r, AccountService s, CancellationToken ct) => s.LoginAsync(r, ct)).Validate<LoginRequest>();
        auth.MapPost("/refresh", (RefreshRequest r, AccountService s, CancellationToken ct) => s.RefreshAsync(r, ct)).Validate<RefreshRequest>();
        auth.MapPost("/logout", async (RefreshRequest r, AccountService s, ICurrentUser u, CancellationToken ct) =>
        {
            await s.LogoutAsync(u.RequireId(), r, ct);
            return Results.NoContent();
        }).RequireAuthorization().Validate<RefreshRequest>();
        auth.MapPost("/change-password", async (ChangePasswordRequest r, AccountService s, ICurrentUser u, CancellationToken ct) =>
        {
            await s.ChangePasswordAsync(u.RequireId(), r, ct);
            return Results.NoContent();
        }).RequireAuthorization().Validate<ChangePasswordRequest>();

        var me = app.MapGroup("/api/me").WithTags("Account").RequireAuthorization();
        me.MapGet("/", (AccountService s, ICurrentUser u, CancellationToken ct) => s.GetMeAsync(u.RequireId(), ct));
        me.MapPut("/", (UpdateProfileRequest r, AccountService s, ICurrentUser u, CancellationToken ct) =>
            s.UpdateProfileAsync(u.RequireId(), r, ct)).Validate<UpdateProfileRequest>();
        me.MapGet("/export.csv", async (ExportService s, ICurrentUser u, CancellationToken ct) =>
            Results.File(System.Text.Encoding.UTF8.GetPreamble().Concat(System.Text.Encoding.UTF8.GetBytes(await s.CsvAsync(u.RequireId(), ct))).ToArray(),
                "text/csv", "palier.csv"));

        // The 3D figure somebody brought: only ever the caller's own.
        me.MapGet("/figure", async (FigureService s, ICurrentUser u, HttpResponse response, CancellationToken ct) =>
        {
            var file = await s.GetAsync(u.RequireId(), ct);
            response.Headers.CacheControl = "no-store"; // the app keeps its copy itself, and deletes it
            return Results.Bytes(file, "application/octet-stream");
        });
        me.MapPut("/figure", (HttpRequest r, FigureService s, ICurrentUser u, CancellationToken ct) => s.KeepAsync(u.RequireId(), r.Body, ct))
            .Accepts<byte[]>("application/octet-stream");
        me.MapDelete("/figure", (FigureService s, ICurrentUser u, CancellationToken ct) => s.DropAsync(u.RequireId(), ct));

        // JWT only: a key cannot manage keys (see ApiKeyHandler).
        var keys = app.MapGroup("/api/api-keys").WithTags("Account").RequireAuthorization();
        keys.MapGet("/", (AccountService s, ICurrentUser u, CancellationToken ct) => s.ListKeysAsync(u.RequireId(), ct));
        keys.MapPost("/", (CreateApiKeyRequest r, AccountService s, ICurrentUser u, CancellationToken ct) =>
            s.CreateKeyAsync(u.RequireId(), r, ct)).Validate<CreateApiKeyRequest>();
        keys.MapDelete("/{id:guid}", async (Guid id, AccountService s, ICurrentUser u, CancellationToken ct) =>
        {
            await s.RevokeKeyAsync(u.RequireId(), id, ct);
            return Results.NoContent();
        });
    }
}
