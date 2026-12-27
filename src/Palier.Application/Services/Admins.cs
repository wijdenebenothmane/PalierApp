using Palier.Domain.Entities;

namespace Palier.Application.Services;

/// <summary>Who may add exercises for everybody: the accounts whose email is in the setting Admin:Emails, separated by commas.</summary>
public sealed class Admins(string? emails)
{
    private readonly HashSet<string> _emails =
        new((emails ?? "").Split([',', ';'], StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries), StringComparer.OrdinalIgnoreCase);

    public bool Include(User user) => _emails.Contains(user.Email);
}
