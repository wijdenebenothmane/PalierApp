using System.Buffers.Text;
using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using Microsoft.Extensions.Logging.Abstractions;
using Microsoft.Extensions.Options;
using Palier.Application.Dtos;
using Palier.Application.Interfaces;
using Palier.Domain.Entities;
using Palier.Infrastructure.Push;

namespace Palier.Tests;

/// <summary>Plays the browser's side of Web Push: checks the signature and decrypts the message, as RFC 8291 and 8292 describe.</summary>
public class WebPushSenderTests
{
    private readonly ECDiffieHellman _browser = ECDiffieHellman.Create(ECCurve.NamedCurves.nistP256);
    private readonly byte[] _auth = RandomNumberGenerator.GetBytes(16);
    private readonly ECDsa _server = ECDsa.Create(ECCurve.NamedCurves.nistP256);
    private readonly Capture _http = new();

    private WebPushSender Sender(bool configured = true)
    {
        var key = _server.ExportParameters(true);
        return new(new HttpClient(_http), Options.Create(new PushOptions
        {
            PublicKey = configured ? Base64Url.EncodeToString(Point(key.Q)) : "",
            PrivateKey = configured ? Base64Url.EncodeToString(key.D!) : "",
            Subject = "https://palier.test"
        }), NullLogger<WebPushSender>.Instance);
    }

    private PushSubscription Subscription => new()
    {
        Endpoint = "https://push.example.com/send/abc",
        P256dh = Base64Url.EncodeToString(Point(_browser.ExportParameters(false).Q)),
        Auth = Base64Url.EncodeToString(_auth)
    };

    private static readonly PushMessage Message = new("Lat pulldown: 62.5 kg", "18 days at 60 kg.", "/exercise/1", "due");
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    [Fact]
    public async Task The_browser_can_read_the_message()
    {
        Assert.Equal(PushOutcome.Sent, await Sender().SendAsync(Subscription, Message, Ct));

        Assert.Equal("aes128gcm", _http.Encoding);
        using var json = JsonDocument.Parse(Decrypt(_http.Body));
        Assert.Equal(Message.Title, json.RootElement.GetProperty("title").GetString());
        Assert.Equal(Message.Body, json.RootElement.GetProperty("body").GetString());
        Assert.Equal(Message.Url, json.RootElement.GetProperty("url").GetString());
    }

    [Fact]
    public async Task The_request_is_signed_for_the_push_service()
    {
        await Sender().SendAsync(Subscription, Message, Ct);

        var parts = _http.Authorization!["vapid ".Length..].Split(',', StringSplitOptions.TrimEntries)
            .Select(p => p.Split('=', 2)).ToDictionary(p => p[0], p => p[1]);
        var token = parts["t"].Split('.');
        Assert.True(_server.VerifyData(Encoding.ASCII.GetBytes($"{token[0]}.{token[1]}"), Base64Url.DecodeFromChars(token[2]), HashAlgorithmName.SHA256));
        using var claims = JsonDocument.Parse(Base64Url.DecodeFromChars(token[1]));
        Assert.Equal("https://push.example.com", claims.RootElement.GetProperty("aud").GetString());
        Assert.Equal("https://palier.test", claims.RootElement.GetProperty("sub").GetString());
    }

    [Theory]
    [InlineData(HttpStatusCode.Gone, PushOutcome.Gone)]
    [InlineData(HttpStatusCode.NotFound, PushOutcome.Gone)]
    [InlineData(HttpStatusCode.InternalServerError, PushOutcome.Failed)]
    public async Task A_dead_subscription_is_told_apart_from_a_passing_failure(HttpStatusCode status, PushOutcome expected)
    {
        _http.Status = status;
        Assert.Equal(expected, await Sender().SendAsync(Subscription, Message, Ct));
    }

    [Fact]
    public async Task Without_keys_push_is_off()
    {
        var sender = Sender(configured: false);
        Assert.Null(sender.PublicKey);
        Assert.Equal(PushOutcome.Failed, await sender.SendAsync(Subscription, Message, Ct));
        Assert.Null(_http.Authorization);
    }

    private static byte[] Point(ECPoint q) => [4, .. q.X!, .. q.Y!];

    private string Decrypt(byte[] body)
    {
        var salt = body[..16];
        var senderKey = body[21..(21 + body[20])];
        var cipher = body[(21 + body[20])..];
        using var sender = ECDiffieHellman.Create(new ECParameters
        {
            Curve = ECCurve.NamedCurves.nistP256,
            Q = new() { X = senderKey[1..33], Y = senderKey[33..65] }
        });
        var shared = _browser.DeriveRawSecretAgreement(sender.PublicKey);
        byte[] info = [.. "WebPush: info\0"u8, .. Point(_browser.ExportParameters(false).Q), .. senderKey];
        var ikm = HKDF.DeriveKey(HashAlgorithmName.SHA256, shared, 32, _auth, info);
        var key = HKDF.DeriveKey(HashAlgorithmName.SHA256, ikm, 16, salt, "Content-Encoding: aes128gcm\0"u8.ToArray());
        var nonce = HKDF.DeriveKey(HashAlgorithmName.SHA256, ikm, 12, salt, "Content-Encoding: nonce\0"u8.ToArray());
        var plain = new byte[cipher.Length - 16];
        using var aes = new AesGcm(key, 16);
        aes.Decrypt(nonce, cipher[..^16], cipher[^16..], plain);
        return Encoding.UTF8.GetString(plain).TrimEnd('\0').TrimEnd('\u0002');
    }

    private sealed class Capture : HttpMessageHandler
    {
        public HttpStatusCode Status { get; set; } = HttpStatusCode.Created;
        public byte[] Body { get; private set; } = [];
        public string? Encoding { get; private set; }
        public string? Authorization { get; private set; }

        protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            Body = await request.Content!.ReadAsByteArrayAsync(ct);
            Encoding = request.Content.Headers.ContentEncoding.SingleOrDefault();
            Authorization = request.Headers.TryGetValues("Authorization", out var values) ? values.Single() : null;
            return new(Status) { Content = new StringContent("") };
        }
    }
}
