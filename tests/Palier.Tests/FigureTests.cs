using System.Text;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Services;
using Palier.Domain.Entities;

namespace Palier.Tests;

/// <summary>The 3D figure of an account: kept, replaced, removed, and only ever given to its owner.</summary>
public class FigureTests
{
    private readonly Fakes _db = new();
    private readonly FigureService _figures;
    private readonly User _sam = new() { Email = "sam@example.com" }, _alex = new() { Email = "alex@example.com" };
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    public FigureTests()
    {
        _figures = new(_db, _db, _db, _db, new Admins(null));
        _db.Users.AddRange([_sam, _alex]);
    }

    private static byte[] File(string content = "anything") => [.. "PLOF"u8, 2, 0, 0, 0, .. "{}"u8, .. Encoding.ASCII.GetBytes(content)];

    [Fact]
    public async Task It_comes_back_as_it_was_and_only_to_its_owner()
    {
        var me = await _figures.KeepAsync(_sam.Id, new MemoryStream(File()), Ct);
        Assert.Equal(16, me.Figure!.Length);
        Assert.Equal(File(), await _figures.GetAsync(_sam.Id, Ct));
        await Assert.ThrowsAsync<NotFoundException>(() => _figures.GetAsync(_alex.Id, Ct));
        Assert.Null(_alex.FigureVersion);
    }

    [Fact]
    public async Task Another_file_takes_its_place_under_another_version()
    {
        var first = await _figures.KeepAsync(_sam.Id, new MemoryStream(File("one")), Ct);
        var second = await _figures.KeepAsync(_sam.Id, new MemoryStream(File("two")), Ct);
        Assert.NotEqual(first.Figure, second.Figure);
        Assert.Equal(first.Figure, (await _figures.KeepAsync(_alex.Id, new MemoryStream(File("one")), Ct)).Figure);
        Assert.Equal(File("two"), await _figures.GetAsync(_sam.Id, Ct));
        Assert.Equal(2, _db.Figures.Count);
    }

    [Fact]
    public async Task Removing_it_leaves_nothing_behind()
    {
        await _figures.KeepAsync(_sam.Id, new MemoryStream(File()), Ct);
        Assert.Null((await _figures.DropAsync(_sam.Id, Ct)).Figure);
        Assert.Empty(_db.Figures);
        await Assert.ThrowsAsync<NotFoundException>(() => _figures.GetAsync(_sam.Id, Ct));
        Assert.Null((await _figures.DropAsync(_sam.Id, Ct)).Figure);
    }

    [Fact]
    public async Task Anything_else_is_refused_and_the_figure_stays()
    {
        var before = await _figures.KeepAsync(_sam.Id, new MemoryStream(File()), Ct);
        var others = new Dictionary<string, byte[]>
        {
            ["nothing"] = [],
            ["the first letters"] = "PLOF"u8.ToArray(),
            ["a picture"] = "RIFF1234WEBPVP8 "u8.ToArray(),
            ["a text longer than the file"] = [.. "PLOF"u8, 0xF0, 0xFF, 0xFF, 0xFF, .. "{}"u8],
            ["too large"] = [.. File(), .. new byte[FigureService.MaxBytes]],
        };
        foreach (var (what, file) in others)
        {
            Assert.True(await Record.ExceptionAsync(() => _figures.KeepAsync(_sam.Id, new MemoryStream(file), Ct)) is ValidationException, what);
            Assert.Equal(before.Figure, _sam.FigureVersion);
        }
        Assert.Equal(File(), await _figures.GetAsync(_sam.Id, Ct));
    }

    private sealed class Fakes : TimeProvider, IUserRepository, IFigureRepository, IUnitOfWork
    {
        public List<User> Users { get; } = [];
        public List<Figure> Figures { get; } = [];

        public void Add(User user) => Users.Add(user);
        public Task<User?> GetAsync(Guid id, CancellationToken ct) => Task.FromResult(Users.Find(u => u.Id == id));
        public Task<User?> GetByEmailAsync(string email, CancellationToken ct) => throw new NotSupportedException();
        public Task<bool> EmailExistsAsync(string email, CancellationToken ct) => throw new NotSupportedException();
        public Task<List<User>> ListForRemindersAsync(CancellationToken ct) => throw new NotSupportedException();

        public void Add(Figure figure) => Figures.Add(figure);
        public void Remove(Figure figure) => Figures.Remove(figure);
        Task<Figure?> IFigureRepository.GetAsync(Guid userId, CancellationToken ct) => Task.FromResult(Figures.Find(f => f.UserId == userId));

        public Task<int> SaveChangesAsync(CancellationToken ct = default) => Task.FromResult(0);
    }
}
