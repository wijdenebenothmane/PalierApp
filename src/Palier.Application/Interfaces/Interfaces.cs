using Palier.Application.Dtos;
using Palier.Domain.Entities;

namespace Palier.Application.Interfaces;

// ── Persistence ────────────────────────────────────────────────────────────

public interface IUnitOfWork
{
    Task<int> SaveChangesAsync(CancellationToken ct = default);
}

public interface IUserRepository
{
    void Add(User user);
    Task<User?> GetAsync(Guid id, CancellationToken ct);
    Task<User?> GetByEmailAsync(string email, CancellationToken ct);
    Task<bool> EmailExistsAsync(string email, CancellationToken ct);
    /// <summary>Users who want reminders and have at least one device to receive them.</summary>
    Task<List<User>> ListForRemindersAsync(CancellationToken ct);
}

public interface ITokenRepository
{
    void Add(RefreshToken token);
    Task<RefreshToken?> GetRefreshAsync(string hash, CancellationToken ct);
    /// <summary>Closes every session, including tokens replaced a moment ago.</summary>
    Task RevokeAllRefreshAsync(Guid userId, DateTime now, CancellationToken ct);

    void Add(ApiKey key);
    Task<List<ApiKey>> ListKeysAsync(Guid userId, CancellationToken ct);
    Task<ApiKey?> GetKeyAsync(Guid userId, Guid id, CancellationToken ct);
    Task<ApiKey?> GetKeyByHashAsync(string hash, CancellationToken ct);
}

/// <summary>One logged set with its date and exercise: enough to replay the whole history.</summary>
public sealed record HistoryRow(Guid ExerciseId, DateOnly Date, int Position, decimal WeightKg, int Reps, bool IsWarmup, bool IsAssumed, decimal? Rpe);

public interface IExerciseRepository
{
    void Add(Exercise exercise);
    void Remove(Exercise exercise);
    /// <summary>Catalogue plus the user's own exercises.</summary>
    Task<List<Exercise>> ListVisibleAsync(Guid userId, CancellationToken ct);
    Task<List<UserExercise>> ListSettingsAsync(Guid userId, CancellationToken ct);
    void Add(UserExercise settings);
    void Remove(UserExercise settings);
    /// <summary>Whether anybody at all has logged it, or has it in a plan.</summary>
    Task<bool> IsUsedAsync(Guid exerciseId, CancellationToken ct);
    Task<ExercisePicture?> GetPictureAsync(Guid exerciseId, CancellationToken ct);
    void Add(ExercisePicture picture);
    void Remove(ExercisePicture picture);
}

public interface IWorkoutRepository
{
    void Add(Workout workout);
    void Remove(Workout workout);
    /// <summary>Tracked, with exercises and sets.</summary>
    Task<Workout?> GetAsync(Guid userId, DateOnly date, CancellationToken ct);
    /// <summary>Read only, newest first.</summary>
    Task<List<Workout>> ListAsync(Guid userId, DateOnly from, DateOnly to, CancellationToken ct);
    Task<Workout?> GetLastAsync(Guid userId, DateOnly until, CancellationToken ct);
    Task<List<HistoryRow>> HistoryAsync(Guid userId, Guid? exerciseId, CancellationToken ct);
    /// <summary>Tracked workouts that contain an exercise.</summary>
    Task<List<Workout>> ListContainingAsync(Guid userId, Guid exerciseId, CancellationToken ct);
}

public interface IPushRepository
{
    void Add(PushSubscription subscription);
    void Remove(PushSubscription subscription);
    Task<PushSubscription?> GetAsync(string endpoint, CancellationToken ct);
    Task<List<PushSubscription>> ListAsync(Guid userId, CancellationToken ct);
}

public interface IPlanRepository
{
    void Add(Plan plan);
    void Remove(Plan plan);
    /// <summary>Tracked, with its days and every exercise it ever had.</summary>
    Task<Plan?> GetAsync(Guid userId, CancellationToken ct);
}

public interface ICardioRepository
{
    void Add(CardioEntry entry);
    void Remove(CardioEntry entry);
    /// <summary>Whoever it belongs to.</summary>
    Task<CardioEntry?> GetAsync(Guid id, CancellationToken ct);
    /// <summary>Read only.</summary>
    Task<List<CardioEntry>> ListAsync(Guid userId, CancellationToken ct);
}

public interface ILinkRepository
{
    void Add(ProfileLink link);
    void Remove(ProfileLink link);
    /// <summary>Tracked, asked by them or of them, with both people.</summary>
    Task<List<ProfileLink>> ListAsync(Guid userId, CancellationToken ct);
    /// <summary>Whether they agreed, whoever asked.</summary>
    Task<bool> AreLinkedAsync(Guid one, Guid other, CancellationToken ct);
}

public interface IFigureRepository
{
    void Add(Figure figure);
    void Remove(Figure figure);
    Task<Figure?> GetAsync(Guid userId, CancellationToken ct);
}

// ── Infrastructure services ────────────────────────────────────────────────

public interface ICurrentUser
{
    /// <summary>Whose training this is about: the caller, or the linked account they are looking at.</summary>
    Guid RequireId();
    string? Language { get; }
}

public interface IJwtTokenService
{
    TimeSpan RefreshTokenLifetime { get; }
    (string Token, DateTime ExpiresAt) CreateAccessToken(User user);
    string GenerateSecret();
    string Hash(string secret);
}

/// <summary>A photo its author lets everybody reuse and change, as long as they are named.</summary>
/// <param name="License">As people write it: "CC BY 2.0".</param>
/// <param name="Page">Where it comes from.</param>
public sealed record FreePhoto(Guid Id, string Title, string? Author, string License, string Page)
{
    public string Credit => string.Join(", ", new[] { Title, Author, License }.Where(x => !string.IsNullOrWhiteSpace(x)));
}

public interface IPhotoLibrary
{
    Task<IReadOnlyList<FreePhoto>> SearchAsync(string words, CancellationToken ct);
    /// <summary>Null when there is no such photo, or it is not free to reuse.</summary>
    Task<FreePhoto?> GetAsync(Guid id, CancellationToken ct);
    /// <summary>A small JPEG or PNG. Null when the library cannot make one.</summary>
    Task<byte[]?> PreviewAsync(Guid id, CancellationToken ct);
}

public interface IPasswordHasher
{
    string Hash(string password);
    bool Verify(string password, string hash);
}

public enum PushOutcome { Sent, Gone, Failed }

public interface IPushSender
{
    /// <summary>Null when the server has no VAPID keys: push is then switched off everywhere.</summary>
    string? PublicKey { get; }
    Task<PushOutcome> SendAsync(PushSubscription subscription, PushMessage message, CancellationToken ct);
}
