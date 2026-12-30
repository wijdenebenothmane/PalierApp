using Microsoft.EntityFrameworkCore;
using Palier.Application.Interfaces;
using Palier.Domain.Entities;
using Palier.Infrastructure.Persistence;

namespace Palier.Infrastructure.Repositories;

public sealed class UserRepository(AppDbContext db) : IUserRepository
{
    public void Add(User user) => db.Users.Add(user);
    public Task<User?> GetAsync(Guid id, CancellationToken ct) => db.Users.FirstOrDefaultAsync(u => u.Id == id, ct);
    public Task<User?> GetByEmailAsync(string email, CancellationToken ct) => db.Users.FirstOrDefaultAsync(u => u.Email == email, ct);
    public Task<bool> EmailExistsAsync(string email, CancellationToken ct) => db.Users.AnyAsync(u => u.Email == email, ct);

    public Task<List<User>> ListForRemindersAsync(CancellationToken ct) =>
        db.Users.AsNoTracking().Where(u => u.NotificationsEnabled && u.PushSubscriptions.Any()).ToListAsync(ct);
}

public sealed class TokenRepository(AppDbContext db) : ITokenRepository
{
    public void Add(RefreshToken token) => db.RefreshTokens.Add(token);

    public Task<RefreshToken?> GetRefreshAsync(string hash, CancellationToken ct) =>
        db.RefreshTokens.Include(t => t.User).FirstOrDefaultAsync(t => t.TokenHash == hash, ct);

    public Task RevokeAllRefreshAsync(Guid userId, DateTime now, CancellationToken ct) =>
        db.RefreshTokens.Where(t => t.UserId == userId && (t.RevokedAt == null || t.ReplacedAt != null))
            .ExecuteUpdateAsync(s => s.SetProperty(t => t.RevokedAt, t => t.RevokedAt ?? now).SetProperty(t => t.ReplacedAt, (DateTime?)null), ct);

    public void Add(ApiKey key) => db.ApiKeys.Add(key);

    public Task<List<ApiKey>> ListKeysAsync(Guid userId, CancellationToken ct) =>
        db.ApiKeys.AsNoTracking().Where(k => k.UserId == userId).OrderByDescending(k => k.CreatedAt).ToListAsync(ct);

    public Task<ApiKey?> GetKeyAsync(Guid userId, Guid id, CancellationToken ct) =>
        db.ApiKeys.FirstOrDefaultAsync(k => k.UserId == userId && k.Id == id, ct);

    public Task<ApiKey?> GetKeyByHashAsync(string hash, CancellationToken ct) =>
        db.ApiKeys.Include(k => k.User).FirstOrDefaultAsync(k => k.KeyHash == hash, ct);
}

public sealed class ExerciseRepository(AppDbContext db) : IExerciseRepository
{
    public void Add(Exercise exercise) => db.Exercises.Add(exercise);
    public void Remove(Exercise exercise) => db.Exercises.Remove(exercise);
    public void Add(UserExercise settings) => db.UserExercises.Add(settings);
    public void Remove(UserExercise settings) => db.UserExercises.Remove(settings);

    public Task<List<Exercise>> ListVisibleAsync(Guid userId, CancellationToken ct) =>
        db.Exercises.Where(e => e.OwnerId == null || e.OwnerId == userId).ToListAsync(ct);

    public Task<List<UserExercise>> ListSettingsAsync(Guid userId, CancellationToken ct) =>
        db.UserExercises.Where(s => s.UserId == userId).ToListAsync(ct);

    public async Task<bool> IsUsedAsync(Guid exerciseId, CancellationToken ct) =>
        await db.WorkoutExercises.AnyAsync(e => e.ExerciseId == exerciseId, ct) || await db.PlanExercises.AnyAsync(e => e.ExerciseId == exerciseId, ct);

    public Task<ExercisePicture?> GetPictureAsync(Guid exerciseId, CancellationToken ct) =>
        db.ExercisePictures.FirstOrDefaultAsync(p => p.ExerciseId == exerciseId, ct);
    public void Add(ExercisePicture picture) => db.ExercisePictures.Add(picture);
    public void Remove(ExercisePicture picture) => db.ExercisePictures.Remove(picture);
}

public sealed class WorkoutRepository(AppDbContext db) : IWorkoutRepository
{
    private IQueryable<Workout> Full(Guid userId) => db.Workouts
        .Include(w => w.Exercises).ThenInclude(e => e.Sets)
        .Include(w => w.Exercises).ThenInclude(e => e.Exercise)
        .AsSplitQuery()
        .Where(w => w.UserId == userId);

    public void Add(Workout workout) => db.Workouts.Add(workout);
    public void Remove(Workout workout) => db.Workouts.Remove(workout);

    public Task<Workout?> GetAsync(Guid userId, DateOnly date, CancellationToken ct) =>
        Full(userId).FirstOrDefaultAsync(w => w.Date == date, ct);

    public Task<List<Workout>> ListAsync(Guid userId, DateOnly from, DateOnly to, CancellationToken ct) =>
        Full(userId).AsNoTracking().Where(w => w.Date >= from && w.Date <= to).OrderByDescending(w => w.Date).ToListAsync(ct);

    public Task<Workout?> GetLastAsync(Guid userId, DateOnly until, CancellationToken ct) =>
        Full(userId).AsNoTracking().Where(w => w.Date <= until).OrderByDescending(w => w.Date).FirstOrDefaultAsync(ct);

    public Task<List<Workout>> ListContainingAsync(Guid userId, Guid exerciseId, CancellationToken ct) =>
        Full(userId).Where(w => w.Exercises.Any(e => e.ExerciseId == exerciseId)).ToListAsync(ct);

    public Task<List<HistoryRow>> HistoryAsync(Guid userId, Guid? exerciseId, CancellationToken ct) =>
        (from s in db.WorkoutSets
         let e = s.WorkoutExercise!
         where e.Workout!.UserId == userId && (exerciseId == null || e.ExerciseId == exerciseId)
         select new HistoryRow(e.ExerciseId, e.Workout!.Date, s.Position, s.WeightKg, s.Reps, s.IsWarmup, s.IsAssumed, s.Rpe))
        .ToListAsync(ct);
}

public sealed class PushRepository(AppDbContext db) : IPushRepository
{
    public void Add(PushSubscription subscription) => db.PushSubscriptions.Add(subscription);
    public void Remove(PushSubscription subscription) => db.PushSubscriptions.Remove(subscription);

    public Task<PushSubscription?> GetAsync(string endpoint, CancellationToken ct) =>
        db.PushSubscriptions.FirstOrDefaultAsync(s => s.Endpoint == endpoint, ct);

    public Task<List<PushSubscription>> ListAsync(Guid userId, CancellationToken ct) =>
        db.PushSubscriptions.Where(s => s.UserId == userId).ToListAsync(ct);
}

public sealed class PlanRepository(AppDbContext db) : IPlanRepository
{
    public void Add(Plan plan) => db.Plans.Add(plan);
    public void Remove(Plan plan) => db.Plans.Remove(plan);

    public Task<Plan?> GetAsync(Guid userId, CancellationToken ct) =>
        db.Plans.Include(p => p.Days).ThenInclude(d => d.Exercises).ThenInclude(e => e.Exercise)
            .Include(p => p.Days).ThenInclude(d => d.Cardio).Include(p => p.Moves).Include(p => p.Skips)
            .AsSplitQuery().FirstOrDefaultAsync(p => p.UserId == userId, ct);
}

public sealed class CardioRepository(AppDbContext db) : ICardioRepository
{
    public void Add(CardioEntry entry) => db.CardioEntries.Add(entry);
    public void Remove(CardioEntry entry) => db.CardioEntries.Remove(entry);
    public Task<CardioEntry?> GetAsync(Guid id, CancellationToken ct) => db.CardioEntries.FirstOrDefaultAsync(e => e.Id == id, ct);
    public Task<List<CardioEntry>> ListAsync(Guid userId, CancellationToken ct) => db.CardioEntries.AsNoTracking().Where(e => e.UserId == userId).ToListAsync(ct);
}

public sealed class LinkRepository(AppDbContext db) : ILinkRepository
{
    public void Add(ProfileLink link) => db.ProfileLinks.Add(link);
    public void Remove(ProfileLink link) => db.ProfileLinks.Remove(link);
    public Task<List<ProfileLink>> ListAsync(Guid userId, CancellationToken ct) =>
        db.ProfileLinks.Include(l => l.From).Include(l => l.To).Where(l => l.FromId == userId || l.ToId == userId).OrderBy(l => l.CreatedAt).ToListAsync(ct);
    public Task<bool> AreLinkedAsync(Guid one, Guid other, CancellationToken ct) =>
        db.ProfileLinks.AnyAsync(l => l.AcceptedAt != null && (l.FromId == one && l.ToId == other || l.FromId == other && l.ToId == one), ct);
}

public sealed class FigureRepository(AppDbContext db) : IFigureRepository
{
    public void Add(Figure figure) => db.Figures.Add(figure);
    public void Remove(Figure figure) => db.Figures.Remove(figure);
    public Task<Figure?> GetAsync(Guid userId, CancellationToken ct) => db.Figures.FirstOrDefaultAsync(f => f.UserId == userId, ct);
}
