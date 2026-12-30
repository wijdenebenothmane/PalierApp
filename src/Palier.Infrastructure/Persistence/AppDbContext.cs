using Microsoft.EntityFrameworkCore;
using Palier.Application.Interfaces;
using Palier.Domain.Common;
using Palier.Domain.Entities;
using Palier.Domain.Enums;

namespace Palier.Infrastructure.Persistence;

public sealed class AppDbContext(DbContextOptions<AppDbContext> options) : DbContext(options), IUnitOfWork
{
    /// <summary>Own schema, so the database can be shared with other apps (one Supabase project for both trackers).</summary>
    public const string Schema = "palier";

    public DbSet<User> Users => Set<User>();
    public DbSet<RefreshToken> RefreshTokens => Set<RefreshToken>();
    public DbSet<ApiKey> ApiKeys => Set<ApiKey>();
    public DbSet<Exercise> Exercises => Set<Exercise>();
    public DbSet<UserExercise> UserExercises => Set<UserExercise>();
    public DbSet<Workout> Workouts => Set<Workout>();
    public DbSet<WorkoutExercise> WorkoutExercises => Set<WorkoutExercise>();
    public DbSet<WorkoutSet> WorkoutSets => Set<WorkoutSet>();
    public DbSet<PushSubscription> PushSubscriptions => Set<PushSubscription>();
    public DbSet<Figure> Figures => Set<Figure>();
    public DbSet<ExercisePicture> ExercisePictures => Set<ExercisePicture>();
    public DbSet<Plan> Plans => Set<Plan>();
    public DbSet<PlanDay> PlanDays => Set<PlanDay>();
    public DbSet<PlanExercise> PlanExercises => Set<PlanExercise>();
    public DbSet<PlanMove> PlanMoves => Set<PlanMove>();
    public DbSet<PlanSkip> PlanSkips => Set<PlanSkip>();

    public DbSet<PlanCardio> PlanCardio => Set<PlanCardio>();
    public DbSet<CardioEntry> CardioEntries => Set<CardioEntry>();
    public DbSet<ProfileLink> ProfileLinks => Set<ProfileLink>();

    protected override void ConfigureConventions(ModelConfigurationBuilder configuration)
    {
        configuration.Properties<Muscle>().HaveConversion<string>().HaveMaxLength(20);
        configuration.Properties<Equipment>().HaveConversion<string>().HaveMaxLength(20);
        configuration.Properties<WorkoutSource>().HaveConversion<string>().HaveMaxLength(20);
        configuration.Properties<PlanRoutine>().HaveConversion<string>().HaveMaxLength(30);
        configuration.Properties<PlanFocus>().HaveConversion<string>().HaveMaxLength(20);
        configuration.Properties<TrainingLevel>().HaveConversion<string>().HaveMaxLength(20);
        configuration.Properties<decimal>().HavePrecision(6, 2);
    }

    protected override void OnModelCreating(ModelBuilder model)
    {
        model.HasDefaultSchema(Schema);

        model.Entity<User>(b =>
        {
            b.ToTable("users");
            b.Property(x => x.Email).HasMaxLength(256);
            b.HasIndex(x => x.Email).IsUnique();
            b.Property(x => x.PasswordHash).HasMaxLength(100);
            b.Property(x => x.DisplayName).HasMaxLength(100);
            b.Property(x => x.Language).HasMaxLength(5);
            b.Property(x => x.TimeZone).HasMaxLength(64);
            b.Property(x => x.FigureVersion).HasMaxLength(16);
        });

        model.Entity<RefreshToken>(b =>
        {
            b.ToTable("refresh_tokens");
            b.Property(x => x.TokenHash).HasMaxLength(64);
            b.HasIndex(x => x.TokenHash).IsUnique();
            b.HasOne(x => x.User).WithMany(u => u.RefreshTokens).HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<ApiKey>(b =>
        {
            b.ToTable("api_keys");
            b.Property(x => x.Name).HasMaxLength(60);
            b.Property(x => x.Prefix).HasMaxLength(16);
            b.Property(x => x.KeyHash).HasMaxLength(64);
            b.HasIndex(x => x.KeyHash).IsUnique();
            b.HasOne(x => x.User).WithMany(u => u.ApiKeys).HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<Exercise>(b =>
        {
            b.ToTable("exercises");
            b.Property(x => x.Slug).HasMaxLength(60);
            b.HasIndex(x => x.Slug).IsUnique();
            b.Property(x => x.NameEn).HasMaxLength(80);
            b.Property(x => x.NameFr).HasMaxLength(80);
            b.Property(x => x.LibraryId).HasMaxLength(10);
            b.Property(x => x.PictureVersion).HasMaxLength(16);
            b.Property(x => x.PictureCredit).HasMaxLength(300);
            b.Property(x => x.PicturePage).HasMaxLength(500);
            b.PrimitiveCollection(x => x.SecondaryMuscles).ElementType().HasConversion<string>();
            b.HasOne(x => x.Owner).WithMany().HasForeignKey(x => x.OwnerId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<UserExercise>(b =>
        {
            b.ToTable("user_exercises");
            b.HasIndex(x => new { x.UserId, x.ExerciseId }).IsUnique();
            b.Property(x => x.Note).HasMaxLength(300);
            b.HasOne(x => x.User).WithMany(u => u.ExerciseSettings).HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
            b.HasOne(x => x.Exercise).WithMany().HasForeignKey(x => x.ExerciseId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<Workout>(b =>
        {
            b.ToTable("workouts");
            b.HasIndex(x => new { x.UserId, x.Date }).IsUnique();
            b.Property(x => x.Title).HasMaxLength(80);
            b.Property(x => x.Notes).HasMaxLength(1000);
            b.HasOne(x => x.User).WithMany(u => u.Workouts).HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<WorkoutExercise>(b =>
        {
            b.ToTable("workout_exercises");
            b.Property(x => x.Note).HasMaxLength(300);
            b.HasOne(x => x.Workout).WithMany(w => w.Exercises).HasForeignKey(x => x.WorkoutId).OnDelete(DeleteBehavior.Cascade);
            // Deleting an exercise must never take training history with it.
            b.HasOne(x => x.Exercise).WithMany().HasForeignKey(x => x.ExerciseId).OnDelete(DeleteBehavior.Restrict);
        });

        model.Entity<WorkoutSet>(b =>
        {
            b.ToTable("workout_sets");
            b.HasOne(x => x.WorkoutExercise).WithMany(e => e.Sets).HasForeignKey(x => x.WorkoutExerciseId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<PushSubscription>(b =>
        {
            b.ToTable("push_subscriptions");
            b.Property(x => x.Endpoint).HasMaxLength(1000);
            b.HasIndex(x => x.Endpoint).IsUnique();
            b.Property(x => x.P256dh).HasMaxLength(200);
            b.Property(x => x.Auth).HasMaxLength(100);
            b.HasOne(x => x.User).WithMany(u => u.PushSubscriptions).HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
        });

        // Apart from the user, whose row is read all the time.
        model.Entity<Figure>(b =>
        {
            b.ToTable("figures");
            b.HasIndex(x => x.UserId).IsUnique();
            b.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<ExercisePicture>(b =>
        {
            b.ToTable("exercise_pictures");
            b.HasIndex(x => x.ExerciseId).IsUnique();
            b.HasOne(x => x.Exercise).WithMany().HasForeignKey(x => x.ExerciseId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<Plan>(b =>
        {
            b.ToTable("plans");
            b.HasIndex(x => x.UserId).IsUnique();
            b.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<PlanDay>(b =>
        {
            b.ToTable("plan_days");
            b.HasIndex(x => x.PlanId);
            b.PrimitiveCollection(x => x.Muscles).ElementType().HasConversion<string>();
            b.HasOne(x => x.Plan).WithMany(p => p.Days).HasForeignKey(x => x.PlanId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<PlanExercise>(b =>
        {
            b.ToTable("plan_exercises");
            b.HasOne(x => x.PlanDay).WithMany(d => d.Exercises).HasForeignKey(x => x.PlanDayId).OnDelete(DeleteBehavior.Cascade);
            b.HasOne(x => x.Exercise).WithMany().HasForeignKey(x => x.ExerciseId).OnDelete(DeleteBehavior.Restrict);
        });

        model.Entity<PlanCardio>(b =>
        {
            b.ToTable("plan_cardio");
            b.Property(x => x.Machine).HasMaxLength(40);
            b.ComplexProperty(x => x.Effort);
            b.HasOne(x => x.PlanDay).WithMany(d => d.Cardio).HasForeignKey(x => x.PlanDayId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<CardioEntry>(b =>
        {
            b.ToTable("cardio_entries");
            b.HasIndex(x => new { x.UserId, x.Date });
            b.Property(x => x.Machine).HasMaxLength(40);
            b.Property(x => x.Note).HasMaxLength(300);
            b.ComplexProperty(x => x.Effort);
            b.HasOne(x => x.User).WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<PlanMove>(b =>
        {
            b.ToTable("plan_moves");
            b.HasIndex(x => new { x.PlanId, x.Date }).IsUnique();
            b.HasOne(x => x.Plan).WithMany(p => p.Moves).HasForeignKey(x => x.PlanId).OnDelete(DeleteBehavior.Cascade);
            b.HasOne(x => x.PlanDay).WithMany().HasForeignKey(x => x.PlanDayId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<PlanSkip>(b =>
        {
            b.ToTable("plan_skips");
            b.HasIndex(x => new { x.PlanId, x.Date, x.ItemId }).IsUnique();
            b.HasOne(x => x.Plan).WithMany(p => p.Skips).HasForeignKey(x => x.PlanId).OnDelete(DeleteBehavior.Cascade);
        });

        model.Entity<ProfileLink>(b =>
        {
            b.ToTable("profile_links");
            b.HasIndex(x => new { x.FromId, x.ToId }).IsUnique();
            b.HasOne(x => x.From).WithMany().HasForeignKey(x => x.FromId).OnDelete(DeleteBehavior.Cascade);
            b.HasOne(x => x.To).WithMany().HasForeignKey(x => x.ToId).OnDelete(DeleteBehavior.Cascade);
        });

        // Ids are generated in code. Without this, EF takes a new child with an id for an existing row.
        foreach (var entity in model.Model.GetEntityTypes().Where(t => typeof(BaseEntity).IsAssignableFrom(t.ClrType)))
            model.Entity(entity.ClrType).Property(nameof(BaseEntity.Id)).ValueGeneratedNever();
    }
}
