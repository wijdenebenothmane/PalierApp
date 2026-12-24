using System.Net;
using System.Text.Json;
using Lib.Net.Http.WebPush;
using Lib.Net.Http.WebPush.Authentication;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Palier.Application.Dtos;
using Palier.Application.Interfaces;

namespace Palier.Infrastructure.Push;

/// <summary>VAPID keys. Leave them empty to run without push.</summary>
public sealed class PushOptions
{
    public const string SectionName = "Push";

    public string? PublicKey { get; set; }
    public string? PrivateKey { get; set; }
    /// <summary>mailto: or https: address the push services can contact.</summary>
    public string Subject { get; set; } = "https://example.com";
}

public sealed class WebPushSender(HttpClient http, IOptions<PushOptions> options, ILogger<WebPushSender> logger) : IPushSender
{
    private static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);
    private readonly PushOptions _options = options.Value;

    public string? PublicKey =>
        string.IsNullOrWhiteSpace(_options.PublicKey) || string.IsNullOrWhiteSpace(_options.PrivateKey) ? null : _options.PublicKey;

    public async Task<PushOutcome> SendAsync(Domain.Entities.PushSubscription subscription, Application.Dtos.PushMessage message, CancellationToken ct)
    {
        if (PublicKey is null) return PushOutcome.Failed;

        using var vapid = new VapidAuthentication(PublicKey, _options.PrivateKey!) { Subject = _options.Subject };
        var client = new PushServiceClient(http) { DefaultAuthentication = vapid };
        var target = new Lib.Net.Http.WebPush.PushSubscription { Endpoint = subscription.Endpoint };
        target.SetKey(PushEncryptionKeyName.P256DH, subscription.P256dh);
        target.SetKey(PushEncryptionKeyName.Auth, subscription.Auth);

        try
        {
            await client.RequestPushMessageDeliveryAsync(target,
                new Lib.Net.Http.WebPush.PushMessage(JsonSerializer.Serialize(message, Json))
                {
                    TimeToLive = (int)TimeSpan.FromHours(20).TotalSeconds,
                    Urgency = PushMessageUrgency.Normal
                }, ct);
            return PushOutcome.Sent;
        }
        catch (PushServiceClientException e) when (e.StatusCode is HttpStatusCode.Gone or HttpStatusCode.NotFound)
        {
            return PushOutcome.Gone;
        }
        catch (Exception e) when (e is PushServiceClientException or HttpRequestException or FormatException or ArgumentException)
        {
            logger.LogWarning(e, "Push failed for subscription {Id}", subscription.Id);
            return PushOutcome.Failed;
        }
    }
}
