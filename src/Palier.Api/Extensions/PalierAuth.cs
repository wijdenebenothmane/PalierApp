using System.Security.Claims;
using System.Text;
using System.Text.Encodings.Web;
using Microsoft.AspNetCore.Authentication;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.Extensions.Options;
using Microsoft.IdentityModel.Tokens;
using Palier.Application.Services;
using Palier.Infrastructure.Security;

namespace Palier.Api.Extensions;

public static class PalierAuth
{
    public const string McpRoute = "/mcp";
    private const string SmartScheme = "JwtOrApiKey";

    public static IServiceCollection AddPalierAuth(this IServiceCollection services, IConfiguration configuration)
    {
        var jwt = configuration.GetSection(JwtOptions.SectionName).Get<JwtOptions>() ?? new JwtOptions();

        services.AddAuthentication(SmartScheme)
            .AddPolicyScheme(SmartScheme, SmartScheme, o => o.ForwardDefaultSelector = context =>
                ApiKeyHandler.AppliesTo(context.Request) ? ApiKeyHandler.SchemeName : JwtBearerDefaults.AuthenticationScheme)
            .AddScheme<AuthenticationSchemeOptions, ApiKeyHandler>(ApiKeyHandler.SchemeName, null)
            .AddJwtBearer(o =>
            {
                o.MapInboundClaims = false;
                o.TokenValidationParameters = new TokenValidationParameters
                {
                    ValidIssuer = jwt.Issuer,
                    ValidAudience = jwt.Audience,
                    // An empty key fails options validation at startup with a clear message; this only avoids a crash before that.
                    IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwt.Key.PadRight(32, '\0'))),
                    ValidateIssuerSigningKey = true,
                    ClockSkew = TimeSpan.FromSeconds(30),
                    NameClaimType = "sub"
                };
            });
        services.AddAuthorization();
        return services;
    }
}

/// <summary>
/// Signs in with a personal key ("Authorization: Bearer pl_..."), on /mcp only: a leaked key can log
/// workouts, but it cannot create more keys or change the password.
/// </summary>
public sealed class ApiKeyHandler(
    IOptionsMonitor<AuthenticationSchemeOptions> options, ILoggerFactory logger, UrlEncoder encoder, AccountService accounts)
    : AuthenticationHandler<AuthenticationSchemeOptions>(options, logger, encoder)
{
    public const string SchemeName = "ApiKey";
    private const string Bearer = "Bearer ";

    public static bool AppliesTo(HttpRequest request) =>
        request.Path.StartsWithSegments(PalierAuth.McpRoute) && Secret(request) is not null;

    protected override async Task<AuthenticateResult> HandleAuthenticateAsync()
    {
        if (Secret(Request) is not { } secret) return AuthenticateResult.NoResult();
        if (await accounts.AuthenticateKeyAsync(secret, Context.RequestAborted) is not { } principal)
            return AuthenticateResult.Fail("Invalid, expired or revoked key.");

        var identity = new ClaimsIdentity(
            [new("sub", principal.UserId.ToString()), new("email", principal.Email), new(CurrentUser.LanguageClaim, principal.Language)],
            SchemeName, "sub", null);
        return AuthenticateResult.Success(new(new ClaimsPrincipal(identity), SchemeName));
    }

    private static string? Secret(HttpRequest request)
    {
        var header = request.Headers.Authorization.ToString();
        if (!header.StartsWith(Bearer, StringComparison.OrdinalIgnoreCase)) return null;
        var value = header[Bearer.Length..].Trim();
        return value.StartsWith(AccountService.KeyPrefix, StringComparison.Ordinal) ? value : null;
    }
}
