using Microsoft.Extensions.Logging;
using Palier.Application.Dtos;
using Palier.Application.Interfaces;
using Palier.Application.Localization;
using Palier.Application.Progression;
using Palier.Domain.Entities;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

/// <summary>Sends "time to go heavier" to browsers. Safe to run as often as you like: it never repeats itself within a week.</summary>
public sealed class ReminderService(
    IUserRepository users, IExerciseRepository exercises, IPushRepository subscriptions, IPushSender push,
    IUnitOfWork unitOfWork, TrainingContextLoader loader, ILogger<ReminderService> logger)
{
    private const int RepeatAfterDays = 7;
    private const int LatestHour = 22;

    public async Task<ReminderRunDto> RunAsync(CancellationToken ct)
    {
        if (push.PublicKey is null) return new(0, 0, 0);

        var (notified, dueTotal) = (0, 0);
        var list = await users.ListForRemindersAsync(ct);
        foreach (var user in list)
        {
            var hour = loader.LocalNow(user).Hour;
            if (hour < user.NotifyHour || hour >= Math.Max(LatestHour, user.NotifyHour + 1)) continue;
            try
            {
                var sent = await NotifyAsync(user, ct);
                dueTotal += sent;
                if (sent > 0) notified++;
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                // One broken account must not stop everyone else's reminders.
                logger.LogError(e, "Reminder failed for user {UserId}", user.Id);
            }
        }
        return new(list.Count, notified, dueTotal);
    }

    private async Task<int> NotifyAsync(User user, CancellationToken ct)
    {
        Lang.Use(user.Language);
        var context = await loader.LoadAsync(user, ct);
        var due = ProgressService.Board(context).Where(p => p.NeedsAttention && IsFresh(p, context)).ToList();
        if (due.Count == 0 || !await SendAsync(user.Id, Compose(due), ct)) return 0;

        foreach (var p in due)
        {
            var settings = context.Settings(p.ExerciseId);
            if (settings is null) exercises.Add(settings = new UserExercise { UserId = user.Id, ExerciseId = p.ExerciseId });
            settings.LastNotifiedOn = context.Today;
            settings.LastNotifiedWeightKg = p.CurrentWeightKg;
        }
        await unitOfWork.SaveChangesAsync(ct);
        return due.Count;
    }

    private static bool IsFresh(ProgressionDto p, TrainingContext context) =>
        context.Settings(p.ExerciseId) is not { LastNotifiedOn: { } on, LastNotifiedWeightKg: { } weight } ||
        weight != p.CurrentWeightKg || context.Today.DayNumber - on.DayNumber >= RepeatAfterDays;

    public static PushMessage Compose(IReadOnlyList<ProgressionDto> due)
    {
        if (due.Count == 1)
            return new($"{due[0].Name} : {due[0].Headline}".Replace(" :", IsFrench ? " :" : ":"), due[0].Reason, $"/exercise/{due[0].ExerciseId}", "palier-due");

        var heavier = due.Count(p => p.Action == ProgressionAction.AddWeight);
        var title = heavier == due.Count
            ? T($"{due.Count} exercises are ready for more weight", $"{due.Count} exercices sont prêts pour plus lourd")
            : T($"{due.Count} exercises to review", $"{due.Count} exercices à revoir");
        var lines = due.Take(4).Select(p => p.Action == ProgressionAction.AddWeight
            ? $"{p.Name} {Kg(p.CurrentWeightKg)} → {Kg(p.NextWeightKg)} kg" : $"{p.Name} · {p.Headline}");
        return new(title, string.Join("\n", lines), "/", "palier-due");
    }

    // ── Devices ────────────────────────────────────────────────────────────

    public async Task SubscribeAsync(Guid userId, PushSubscriptionRequest request, CancellationToken ct)
    {
        var existing = await subscriptions.GetAsync(request.Endpoint, ct);
        if (existing is null) subscriptions.Add(existing = new PushSubscription { Endpoint = request.Endpoint });
        // The same browser may now belong to someone else who signed in on it.
        (existing.UserId, existing.P256dh, existing.Auth) = (userId, request.P256dh, request.Auth);
        await unitOfWork.SaveChangesAsync(ct);
    }

    public async Task UnsubscribeAsync(Guid userId, string endpoint, CancellationToken ct)
    {
        if (await subscriptions.GetAsync(endpoint, ct) is not { } s || s.UserId != userId) return;
        subscriptions.Remove(s);
        await unitOfWork.SaveChangesAsync(ct);
    }

    public Task<bool> SendTestAsync(Guid userId, CancellationToken ct) => SendAsync(userId, new(
        T("Notifications are on", "Les notifications sont actives"),
        T("Palier will tell you here when it is time to go heavier.", "Palier vous préviendra ici quand il sera temps de monter en charge."),
        "/", "palier-test"), ct);

    /// <summary>True when at least one device accepted it. Forgets devices that no longer exist.</summary>
    private async Task<bool> SendAsync(Guid userId, PushMessage message, CancellationToken ct)
    {
        var delivered = false;
        foreach (var s in await subscriptions.ListAsync(userId, ct))
        {
            var outcome = await push.SendAsync(s, message, ct);
            delivered |= outcome == PushOutcome.Sent;
            if (outcome == PushOutcome.Gone) subscriptions.Remove(s);
        }
        await unitOfWork.SaveChangesAsync(ct);
        return delivered;
    }
}
