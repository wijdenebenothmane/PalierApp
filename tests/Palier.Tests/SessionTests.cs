using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Services;
using Palier.Domain.Entities;

namespace Palier.Tests;

/// <summary>Renewing a session: forgiving with a bad connection, strict with a stolen token.</summary>
public class SessionTests
{
    private readonly Fakes _db = new();
    private readonly AccountService _accounts;
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    public SessionTests() => _accounts = new(_db, _db, _db, _db, _db, _db, new Admins(null));

    private async Task<string> SignUp() =>
        (await _accounts.RegisterAsync(new("sam@example.com", "secret-1", "Sam", "en", null), Ct)).RefreshToken;

    private async Task<string> Renew(string token) => (await _accounts.RefreshAsync(new(token), Ct)).RefreshToken;

    [Fact]
    public async Task Renewing_gives_a_new_token()
    {
        var first = await SignUp();
        var second = await Renew(first);
        Assert.NotEqual(first, second);
        await Renew(second);
    }

    [Fact]
    public async Task A_lost_answer_can_be_asked_again()
    {
        var first = await SignUp();
        await Renew(first);
        _db.Advance(TimeSpan.FromSeconds(20));
        var retried = await Renew(first);
        await Renew(retried);
    }

    [Fact]
    public async Task An_old_token_coming_back_later_closes_every_session()
    {
        var first = await SignUp();
        var second = await Renew(first);
        _db.Advance(TimeSpan.FromMinutes(5));
        await Assert.ThrowsAsync<UnauthorizedException>(() => Renew(first));
        await Assert.ThrowsAsync<UnauthorizedException>(() => Renew(second));
    }

    [Fact]
    public async Task A_new_password_closes_even_a_token_replaced_a_moment_ago()
    {
        var first = await SignUp();
        var second = await Renew(first);
        await _accounts.ChangePasswordAsync(_db.User!.Id, new("secret-1", "secret-2"), Ct);
        await Assert.ThrowsAsync<UnauthorizedException>(() => Renew(first));
        await Assert.ThrowsAsync<UnauthorizedException>(() => Renew(second));
    }

    [Fact]
    public async Task Signing_out_closes_the_session_at_once()
    {
        var token = await SignUp();
        await _accounts.LogoutAsync(_db.User!.Id, new(token), Ct);
        await Assert.ThrowsAsync<UnauthorizedException>(() => Renew(token));
    }

    private sealed class Fakes : TimeProvider, IUserRepository, ITokenRepository, IUnitOfWork, IPasswordHasher, IJwtTokenService
    {
        private readonly List<RefreshToken> _tokens = [];
        private DateTimeOffset _now = new(2026, 3, 1, 10, 0, 0, TimeSpan.Zero);
        private int _secrets;

        public User? User { get; private set; }
        public void Advance(TimeSpan by) => _now += by;
        public override DateTimeOffset GetUtcNow() => _now;

        public void Add(User user) => User = user;
        public Task<User?> GetAsync(Guid id, CancellationToken ct) => Task.FromResult(User);
        public Task<User?> GetByEmailAsync(string email, CancellationToken ct) => Task.FromResult(User);
        public Task<bool> EmailExistsAsync(string email, CancellationToken ct) => Task.FromResult(User is not null);
        public Task<List<User>> ListForRemindersAsync(CancellationToken ct) => throw new NotSupportedException();

        public void Add(RefreshToken token) { token.User = User; _tokens.Add(token); }
        public Task<RefreshToken?> GetRefreshAsync(string hash, CancellationToken ct) => Task.FromResult(_tokens.Find(t => t.TokenHash == hash));
        public Task RevokeAllRefreshAsync(Guid userId, DateTime now, CancellationToken ct)
        {
            foreach (var t in _tokens) { t.RevokedAt ??= now; t.ReplacedAt = null; }
            return Task.CompletedTask;
        }
        public void Add(ApiKey key) => throw new NotSupportedException();
        public Task<List<ApiKey>> ListKeysAsync(Guid userId, CancellationToken ct) => throw new NotSupportedException();
        public Task<ApiKey?> GetKeyAsync(Guid userId, Guid id, CancellationToken ct) => throw new NotSupportedException();
        public Task<ApiKey?> GetKeyByHashAsync(string hash, CancellationToken ct) => throw new NotSupportedException();
        public Task<int> SaveChangesAsync(CancellationToken ct = default) => Task.FromResult(0);

        public TimeSpan RefreshTokenLifetime => TimeSpan.FromDays(60);
        public (string Token, DateTime ExpiresAt) CreateAccessToken(User user) => ("access", _now.UtcDateTime.AddMinutes(15));
        public string GenerateSecret() => $"secret{++_secrets}";
        public string Hash(string secret) => $"#{secret}";
        public bool Verify(string password, string hash) => Hash(password) == hash;
    }
}
