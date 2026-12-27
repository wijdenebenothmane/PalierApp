using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Serialization;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using static Palier.Application.Localization.Lang;

namespace Palier.Infrastructure.Photos;

/// <summary>
/// Openverse, a search engine for freely licensed photos. Without an account it answers ten searches a day, so what it said is
/// remembered. Only its own previews are ever fetched, never an address found in an answer.
/// </summary>
public sealed class OpenversePhotos(HttpClient http) : IPhotoLibrary
{
    public const string Address = "https://api.openverse.org/v1/images/";
    /// <summary>These allow a smaller copy. The ones that forbid changes or commercial use are left alone.</summary>
    private static readonly string[] Free = ["cc0", "pdm", "by", "by-sa"];
    private const int MaxBytes = 1 << 20, MaxRemembered = 200;
    private static readonly ConcurrentDictionary<string, IReadOnlyList<FreePhoto>> Remembered = new(StringComparer.OrdinalIgnoreCase);

    private sealed record Answer(Item[]? Results);

    private sealed record Item(
        Guid Id, string? Title, string? Creator, string? License, [property: JsonPropertyName("license_version")] string? Version,
        [property: JsonPropertyName("foreign_landing_url")] string? Page, bool Mature, [property: JsonPropertyName("unstable__sensitivity")] string[]? Sensitivity);

    public async Task<IReadOnlyList<FreePhoto>> SearchAsync(string words, CancellationToken ct)
    {
        words = words.Trim();
        if (Remembered.TryGetValue(words, out var known)) return known;
        using var response = await SendAsync($"?q={Uri.EscapeDataString(words)}&license={string.Join(',', Free)}&page_size=12", ct);
        if (response.StatusCode == HttpStatusCode.TooManyRequests)
            throw new ConflictException(T(
                "The free photo search has reached its limit for today. Try again tomorrow, or add a photo of your own in the app.",
                "La recherche de photos libres a atteint sa limite pour aujourd'hui. Réessayez demain, ou ajoutez votre propre photo dans l'app."));
        if (!response.IsSuccessStatusCode) throw Unavailable();
        var found = (await ReadAsync<Answer>(response, ct))?.Results?.Select(ToPhoto).OfType<FreePhoto>().ToList() ?? [];
        if (Remembered.Count >= MaxRemembered) Remembered.Clear();
        return Remembered[words] = found;
    }

    public async Task<FreePhoto?> GetAsync(Guid id, CancellationToken ct)
    {
        using var response = await SendAsync($"{id}/", ct);
        if (response.StatusCode == HttpStatusCode.NotFound) return null;
        if (!response.IsSuccessStatusCode) throw Unavailable();
        return await ReadAsync<Item>(response, ct) is { } item ? ToPhoto(item) : null;
    }

    public async Task<byte[]?> PreviewAsync(Guid id, CancellationToken ct)
    {
        try
        {
            using var response = await SendAsync($"{id}/thumb/", ct);
            if (!response.IsSuccessStatusCode || response.Content.Headers.ContentLength > MaxBytes) return null;
            await using var body = await response.Content.ReadAsStreamAsync(ct);
            using var read = new MemoryStream();
            var part = new byte[81920];
            for (int n; (n = await body.ReadAsync(part, ct)) > 0;)
            {
                if (read.Length + n > MaxBytes) return null;
                read.Write(part, 0, n);
            }
            return read.ToArray();
        }
        catch (Exception e) when (e is ConflictException or HttpRequestException or IOException) { return null; }
    }

    private async Task<HttpResponseMessage> SendAsync(string path, CancellationToken ct)
    {
        try { return await http.GetAsync(new Uri(Address + path), HttpCompletionOption.ResponseHeadersRead, ct); }
        catch (Exception e) when (e is HttpRequestException || e is TaskCanceledException && !ct.IsCancellationRequested) { throw Unavailable(); }
    }

    private static async Task<T?> ReadAsync<T>(HttpResponseMessage response, CancellationToken ct) where T : class
    {
        try { return await response.Content.ReadFromJsonAsync<T>(ct); }
        catch (Exception e) when (e is System.Text.Json.JsonException or HttpRequestException) { throw Unavailable(); }
    }

    private static ConflictException Unavailable() => new(T("The free photo search does not answer right now.", "La recherche de photos libres ne répond pas pour le moment."));

    private static FreePhoto? ToPhoto(Item x)
    {
        if (x.Mature || x.Sensitivity is { Length: > 0 } || !Free.Contains(x.License)) return null;
        if (!Uri.TryCreate(x.Page, UriKind.Absolute, out var page) || page.Scheme != Uri.UriSchemeHttps || x.Page!.Length > 500) return null;
        var license = x.License switch { "cc0" => "CC0", "pdm" => "domaine public", _ => $"CC {x.License!.ToUpperInvariant()} {x.Version}".Trim() };
        return new(x.Id, Short(x.Title) ?? "Photo", Short(x.Creator), x.License == "pdm" ? T("public domain", license) : license, x.Page!);
    }

    private static string? Short(string? text) => text?.Trim() is not { Length: > 0 } t ? null : t.Length <= 100 ? t : t[..99] + "…";
}
