using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Services;
using Palier.Domain.Entities;

namespace Palier.Tests;

public class LinkTests
{
    private readonly Fakes _db = new();
    private readonly LinkService _links;
    private readonly User _sam, _lea;
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    public LinkTests()
    {
        _links = new(_db, _db, _db, _db);
        _db.Users.Add(_sam = new User { Email = "sam@example.com", DisplayName = "Sam" });
        _db.Users.Add(_lea = new User { Email = "lea@example.com", DisplayName = "Lea" });
    }

    private Task<LinkDto> Ask(User from, User to) => _links.AskAsync(from.Id, new(to.Email), Ct);
    private async Task Views(bool open)
    {
        Assert.Equal(open, await _links.MayViewAsync(_sam.Id, _lea.Id, Ct));
        Assert.Equal(open, await _links.MayViewAsync(_lea.Id, _sam.Id, Ct));
    }

    [Fact]
    public async Task A_link_opens_both_profiles_once_the_other_accepts()
    {
        var asked = await Ask(_sam, _lea);
        Assert.Equal((LinkStatus.Sent, "Lea"), (asked.Status, asked.Name));
        Assert.Equal((LinkStatus.Received, "Sam"), (await _links.ListAsync(_lea.Id, Ct)) is [var r] ? (r.Status, r.Name) : default);
        await Views(false);

        // The one who asked cannot answer for the other.
        await Assert.ThrowsAsync<NotFoundException>(() => _links.AcceptAsync(_sam.Id, asked.Id, Ct));
        Assert.Equal(LinkStatus.Linked, (await _links.AcceptAsync(_lea.Id, asked.Id, Ct)).Status);
        await Views(true);

        await _links.RemoveAsync(_sam.Id, asked.Id, Ct);
        await Views(false);
        Assert.Empty(_db.Links);
    }

    [Fact]
    public async Task Asking_twice_changes_nothing_and_asking_back_accepts()
    {
        await Ask(_sam, _lea);
        Assert.Equal(LinkStatus.Sent, (await Ask(_sam, _lea)).Status);
        Assert.Single(_db.Links);
        Assert.Equal(LinkStatus.Linked, (await Ask(_lea, _sam)).Status);
        Assert.Single(_db.Links);
    }

    [Fact]
    public async Task Nobody_links_to_themselves_to_a_stranger_or_without_end()
    {
        await Assert.ThrowsAsync<ValidationException>(() => Ask(_sam, _sam));
        await Assert.ThrowsAsync<NotFoundException>(() => _links.AskAsync(_sam.Id, new("who@example.com"), Ct));
        for (var i = 0; i < LinkService.MaxLinks; i++)
        {
            var friend = new User { Email = $"f{i}@example.com" };
            _db.Users.Add(friend);
            await Ask(_sam, friend);
        }
        await Assert.ThrowsAsync<ConflictException>(() => Ask(_sam, _lea));
    }

    private sealed class Fakes : TimeProvider, IUserRepository, ILinkRepository, IUnitOfWork
    {
        public List<User> Users { get; } = [];
        public List<ProfileLink> Links { get; } = [];

        public void Add(User user) => Users.Add(user);
        public Task<User?> GetAsync(Guid id, CancellationToken ct) => Task.FromResult(Users.Find(u => u.Id == id));
        public Task<User?> GetByEmailAsync(string email, CancellationToken ct) => Task.FromResult(Users.Find(u => u.Email == email));
        public Task<bool> EmailExistsAsync(string email, CancellationToken ct) => throw new NotSupportedException();
        public Task<List<User>> ListForRemindersAsync(CancellationToken ct) => throw new NotSupportedException();

        public void Add(ProfileLink link) => Links.Add(link);
        public void Remove(ProfileLink link) => Links.Remove(link);
        public Task<List<ProfileLink>> ListAsync(Guid userId, CancellationToken ct) => Task.FromResult(Links.FindAll(l => l.FromId == userId || l.ToId == userId));
        public Task<bool> AreLinkedAsync(Guid one, Guid other, CancellationToken ct) =>
            Task.FromResult(Links.Exists(l => l.AcceptedAt is not null && (l.FromId == one && l.ToId == other || l.FromId == other && l.ToId == one)));

        public Task<int> SaveChangesAsync(CancellationToken ct = default) => Task.FromResult(0);
    }
}
