using Palier.Domain.Common;

namespace Palier.Domain.Entities;

public class User : BaseEntity
{
    public const int DefaultReviewDays = 14;

    public string Email { get; set; } = string.Empty;
    public string PasswordHash { get; set; } = string.Empty;
    public string DisplayName { get; set; } = string.Empty;
    /// <summary>"fr" or "en".</summary>
    public string Language { get; set; } = "en";

    /// <summary>Days spent at the same weight before Palier says it is time to go heavier.</summary>
    public int ReviewDays { get; set; } = DefaultReviewDays;
    public int WeeklySessionsGoal { get; set; } = 4;

    public bool NotificationsEnabled { get; set; } = true;
    /// <summary>Local hour (0-23) from which reminders may be sent.</summary>
    public int NotifyHour { get; set; } = 9;
    /// <summary>IANA id. Decides what "today" means and when the reminder goes out.</summary>
    public string TimeZone { get; set; } = "Europe/Paris";

    /// <summary>Changes with the file of the <see cref="Figure"/>, so that a device knows whether it has the right one. Null without a figure.</summary>
    public string? FigureVersion { get; set; }

    public ICollection<RefreshToken> RefreshTokens { get; set; } = [];
    public ICollection<ApiKey> ApiKeys { get; set; } = [];
    public ICollection<Workout> Workouts { get; set; } = [];
    public ICollection<UserExercise> ExerciseSettings { get; set; } = [];
    public ICollection<PushSubscription> PushSubscriptions { get; set; } = [];
}
