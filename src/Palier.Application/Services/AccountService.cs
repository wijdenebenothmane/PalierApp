using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Domain.Entities;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

/// <summary>Accounts, sessions, preferences and MCP access keys.</summary>
public sealed class AccountService(
    IUserRepository users, ITokenRepository tokens, IUnitOfWork unitOfWork,
    IPasswordHasher hasher, IJwtTokenService jwt, TimeProvider clock, Admins admins)
{
    public const string KeyPrefix = "pl_";
    private const int MaxActiveKeys = 10;
    /// <summary>The answer carrying the new token can get lost on a bad connection, or two tabs can renew together.</summary>
    private static readonly TimeSpan ReplacedTokenGrace = TimeSpan.FromMinutes(1);
    private static readonly TimeSpan LastUsedGranularity = TimeSpan.FromMinutes(10);

    private DateTime Now => clock.GetUtcNow().UtcDateTime;

    public async Task<AuthResponse> RegisterAsync(RegisterRequest request, CancellationToken ct)
    {
        var email = Normalize(request.Email);
        if (await users.EmailExistsAsync(email, ct))
            throw new ConflictException(T("An account already exists with this email.", "Un compte existe déjà avec cet email."));

        var user = new User
        {
            Email = email,
            DisplayName = request.DisplayName.Trim(),
            PasswordHash = hasher.Hash(request.Password),
            Language = request.Language ?? Current
        };
        if (request.TimeZone is { } tz && TimeZoneInfo.TryFindSystemTimeZoneById(tz, out _)) user.TimeZone = tz;
        users.Add(user);
        return await IssueAsync(user, ct);
    }

    public async Task<AuthResponse> LoginAsync(LoginRequest request, CancellationToken ct)
    {
        var user = await users.GetByEmailAsync(Normalize(request.Email), ct);
        if (user is null || !hasher.Verify(request.Password, user.PasswordHash))
            throw new UnauthorizedException(T("Wrong email or password.", "Email ou mot de passe incorrect."));
        return await IssueAsync(user, ct);
    }

    public async Task<AuthResponse> RefreshAsync(RefreshRequest request, CancellationToken ct)
    {
        var token = await tokens.GetRefreshAsync(jwt.Hash(request.RefreshToken), ct);
        if (token?.User is null) throw SessionExpired();
        if (token.RevokedAt is not null)
        {
            if (token.ReplacedAt is { } replaced && Now - replaced < ReplacedTokenGrace) return await IssueAsync(token.User, ct);
            // A used token coming back later means it was copied: close every session.
            await tokens.RevokeAllRefreshAsync(token.UserId, Now, ct);
            throw SessionExpired();
        }
        if (!token.IsActive(Now)) throw SessionExpired();

        token.RevokedAt = token.ReplacedAt = Now;
        return await IssueAsync(token.User, ct);
    }

    public async Task LogoutAsync(Guid userId, RefreshRequest request, CancellationToken ct)
    {
        var token = await tokens.GetRefreshAsync(jwt.Hash(request.RefreshToken), ct);
        if (token is null || token.UserId != userId || !token.IsActive(Now)) return;
        token.RevokedAt = Now;
        await unitOfWork.SaveChangesAsync(ct);
    }

    public async Task<UserDto> GetMeAsync(Guid userId, CancellationToken ct) => ToDto(await RequireAsync(userId, ct), admins);

    public async Task<UserDto> UpdateProfileAsync(Guid userId, UpdateProfileRequest r, CancellationToken ct)
    {
        var user = await RequireAsync(userId, ct);
        user.DisplayName = r.DisplayName?.Trim() ?? user.DisplayName;
        user.Language = r.Language ?? user.Language;
        user.ReviewDays = r.ReviewDays ?? user.ReviewDays;
        user.WeeklySessionsGoal = r.WeeklySessionsGoal ?? user.WeeklySessionsGoal;
        user.NotificationsEnabled = r.NotificationsEnabled ?? user.NotificationsEnabled;
        user.NotifyHour = r.NotifyHour ?? user.NotifyHour;
        user.TimeZone = r.TimeZone ?? user.TimeZone;
        user.UpdatedAt = Now;
        await unitOfWork.SaveChangesAsync(ct);
        return ToDto(user, admins);
    }

    public async Task ChangePasswordAsync(Guid userId, ChangePasswordRequest request, CancellationToken ct)
    {
        var user = await RequireAsync(userId, ct);
        if (!hasher.Verify(request.CurrentPassword, user.PasswordHash))
            throw new ValidationException(nameof(request.CurrentPassword), T("Current password is wrong.", "Mot de passe actuel incorrect."));
        user.PasswordHash = hasher.Hash(request.NewPassword);
        user.UpdatedAt = Now;
        await unitOfWork.SaveChangesAsync(ct);
        await tokens.RevokeAllRefreshAsync(userId, Now, ct);
    }

    // ── Access keys ────────────────────────────────────────────────────────

    public async Task<IReadOnlyList<ApiKeyDto>> ListKeysAsync(Guid userId, CancellationToken ct) =>
        [.. (await tokens.ListKeysAsync(userId, ct)).Where(k => k.IsActive(Now)).Select(ToDto)];

    public async Task<CreatedApiKeyDto> CreateKeyAsync(Guid userId, CreateApiKeyRequest request, CancellationToken ct)
    {
        if ((await tokens.ListKeysAsync(userId, ct)).Count(k => k.IsActive(Now)) >= MaxActiveKeys)
            throw new ConflictException(T($"You already have {MaxActiveKeys} keys. Delete one first.", $"Vous avez déjà {MaxActiveKeys} clés. Supprimez-en une d'abord."));

        var secret = KeyPrefix + jwt.GenerateSecret();
        var key = new ApiKey
        {
            UserId = userId,
            Name = request.Name.Trim(),
            Prefix = secret[..8],
            KeyHash = jwt.Hash(secret),
            ExpiresAt = request.ExpiresInDays is { } days ? Now.AddDays(days) : null
        };
        tokens.Add(key);
        await unitOfWork.SaveChangesAsync(ct);
        return new(ToDto(key), secret);
    }

    public async Task RevokeKeyAsync(Guid userId, Guid id, CancellationToken ct)
    {
        var key = await tokens.GetKeyAsync(userId, id, ct) ?? throw new NotFoundException(T("Key not found.", "Clé introuvable."));
        key.RevokedAt ??= Now;
        await unitOfWork.SaveChangesAsync(ct);
    }

    public async Task<ApiKeyPrincipal?> AuthenticateKeyAsync(string secret, CancellationToken ct)
    {
        var key = await tokens.GetKeyByHashAsync(jwt.Hash(secret), ct);
        if (key?.User is null || !key.IsActive(Now)) return null;
        if (key.LastUsedAt is null || Now - key.LastUsedAt > LastUsedGranularity)
        {
            key.LastUsedAt = Now;
            await unitOfWork.SaveChangesAsync(ct);
        }
        return new(key.UserId, key.User.Email, key.User.Language);
    }

    // ── Helpers ────────────────────────────────────────────────────────────

    private async Task<User> RequireAsync(Guid id, CancellationToken ct) =>
        await users.GetAsync(id, ct) ?? throw new UnauthorizedException();

    private async Task<AuthResponse> IssueAsync(User user, CancellationToken ct)
    {
        var (access, expiresAt) = jwt.CreateAccessToken(user);
        var refresh = jwt.GenerateSecret();
        tokens.Add(new RefreshToken { UserId = user.Id, TokenHash = jwt.Hash(refresh), ExpiresAt = Now.Add(jwt.RefreshTokenLifetime) });
        await unitOfWork.SaveChangesAsync(ct);
        return new(access, expiresAt, refresh, ToDto(user, admins));
    }

    private static UnauthorizedException SessionExpired() =>
        new(T("Your session has expired. Sign in again.", "Votre session a expiré. Reconnectez-vous."));

    private static string Normalize(string email) => email.Trim().ToLowerInvariant();

    internal static UserDto ToDto(User u, Admins admins) => new(u.Id, u.Email, u.DisplayName, u.Language, u.ReviewDays,
        u.WeeklySessionsGoal, u.NotificationsEnabled, u.NotifyHour, u.TimeZone, u.CreatedAt, u.FigureVersion, admins.Include(u));

    private static ApiKeyDto ToDto(ApiKey k) => new(k.Id, k.Name, k.Prefix, k.CreatedAt, k.ExpiresAt, k.LastUsedAt, k.RevokedAt);
}
