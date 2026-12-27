using System.Net;
using Palier.Application.Exceptions;
using Palier.Application.Localization;
using Palier.Infrastructure.Photos;

namespace Palier.Tests;

/// <summary>What Openverse answers, as seen on 2026-12-27, and what is let through.</summary>
public class OpenversePhotosTests
{
    private readonly Web _web = new();
    private readonly OpenversePhotos _photos;
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    public OpenversePhotosTests()
    {
        Lang.Use("en");
        _photos = new(new HttpClient(_web));
    }

    private static string Item(string license = "by-sa", string page = "https://commons.wikimedia.org/w/index.php?curid=1", bool mature = false, string sensitivity = "") =>
        $$"""{"id":"{{Guid.NewGuid()}}","title":"Leg Press Machine","creator":"Paul","license":"{{license}}","license_version":"4.0","foreign_landing_url":"{{page}}","mature":{{(mature ? "true" : "false")}},"unstable__sensitivity":[{{sensitivity}}]}""";

    [Fact]
    public async Task Only_decent_and_free_photos_come_through_and_a_search_is_asked_once()
    {
        _web.Answer = $$"""{"results":[{{Item()}},{{Item("by-nc")}},{{Item("by-nd")}},{{Item(mature: true)}},{{Item(sensitivity: "\"sensitive_text\"")}},{{Item(page: "javascript:alert(1)")}}]}""";
        var words = $"leg press & {Guid.NewGuid()}";
        var photo = Assert.Single(await _photos.SearchAsync(words, Ct));
        Assert.Equal("Leg Press Machine, Paul, CC BY-SA 4.0", photo.Credit);
        Assert.Contains("q=leg%20press%20%26%20", _web.Asked.Single());
        await _photos.SearchAsync(words.ToUpperInvariant(), Ct);
        Assert.Single(_web.Asked);
    }

    [Fact]
    public async Task Trouble_is_said_in_words_and_not_remembered()
    {
        var words = $"{Guid.NewGuid()}";
        _web.Status = HttpStatusCode.TooManyRequests;
        Assert.Contains("limit for today", (await Assert.ThrowsAsync<ConflictException>(() => _photos.SearchAsync(words, Ct))).Message);
        (_web.Status, _web.Answer) = (HttpStatusCode.OK, "<html>");
        await Assert.ThrowsAsync<ConflictException>(() => _photos.SearchAsync(words, Ct));
        _web.Answer = """{"results":[]}""";
        Assert.Empty(await _photos.SearchAsync(words, Ct));
    }

    [Fact]
    public async Task A_photo_is_checked_again_when_it_is_taken()
    {
        _web.Answer = Item("by-nc");
        Assert.Null(await _photos.GetAsync(Guid.NewGuid(), Ct));
        _web.Status = HttpStatusCode.NotFound;
        Assert.Null(await _photos.GetAsync(Guid.NewGuid(), Ct));
        _web.Status = HttpStatusCode.FailedDependency;
        Assert.Null(await _photos.PreviewAsync(Guid.NewGuid(), Ct));
        (_web.Status, _web.Answer) = (HttpStatusCode.OK, new string('x', 2 << 20));
        Assert.Null(await _photos.PreviewAsync(Guid.NewGuid(), Ct));
        Assert.All(_web.Asked, x => Assert.StartsWith(OpenversePhotos.Address, x));
    }

    private sealed class Web : HttpMessageHandler
    {
        public string Answer { get; set; } = "";
        public HttpStatusCode Status { get; set; } = HttpStatusCode.OK;
        public List<string> Asked { get; } = [];

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken ct)
        {
            Asked.Add(request.RequestUri!.AbsoluteUri);
            return Task.FromResult(new HttpResponseMessage(Status) { Content = new StringContent(Answer) });
        }
    }
}
