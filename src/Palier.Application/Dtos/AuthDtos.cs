namespace Palier.Application.Dtos;

public sealed record RegisterRequest(string Email, string Password, string DisplayName, string? Language = null, string? TimeZone = null);

public sealed record LoginRequest(string Email, string Password);

public sealed record RefreshRequest(string RefreshToken);

public sealed record ChangePasswordRequest(string CurrentPassword, string NewPassword);

/// <summary>Null fields are left unchanged.</summary>
public sealed record UpdateProfileRequest(
    string? DisplayName = null, string? Language = null, int? ReviewDays = null, int? WeeklySessionsGoal = null,
    bool? NotificationsEnabled = null, int? NotifyHour = null, string? TimeZone = null);

/// <param name="Figure">Changes with the 3D figure the user brought. Null without one.</param>
/// <param name="IsAdmin">May add exercises for everybody.</param>
public sealed record UserDto(
    Guid Id, string Email, string DisplayName, string Language, int ReviewDays, int WeeklySessionsGoal,
    bool NotificationsEnabled, int NotifyHour, string TimeZone, DateTime CreatedAt, string? Figure, bool IsAdmin);

public sealed record AuthResponse(string AccessToken, DateTime AccessTokenExpiresAt, string RefreshToken, UserDto User);

public sealed record CreateApiKeyRequest(string Name, int? ExpiresInDays);

public sealed record ApiKeyDto(
    Guid Id, string Name, string Prefix, DateTime CreatedAt, DateTime? ExpiresAt, DateTime? LastUsedAt, DateTime? RevokedAt);

/// <summary>The secret is only ever returned here.</summary>
public sealed record CreatedApiKeyDto(ApiKeyDto Key, string Secret);

public sealed record ApiKeyPrincipal(Guid UserId, string Email, string Language);
