using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Domain.Entities;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

/// <summary>Who may look at whose training. Looking only: everybody changes nothing but their own.</summary>
public sealed class LinkService(ILinkRepository links, IUserRepository users, IUnitOfWork unitOfWork, TimeProvider clock)
{
    public const int MaxLinks = 10;

    public async Task<IReadOnlyList<LinkDto>> ListAsync(Guid userId, CancellationToken ct) =>
        [.. (await links.ListAsync(userId, ct)).Select(l => ToDto(l, userId)).OrderBy(l => l.Status).ThenBy(l => l.Name)];

    /// <summary>Asks somebody. When they had already asked, both agree and it is done.</summary>
    public async Task<LinkDto> AskAsync(Guid userId, LinkRequest request, CancellationToken ct)
    {
        var me = await users.GetAsync(userId, ct) ?? throw new UnauthorizedException();
        var other = await users.GetByEmailAsync(request.Email.Trim().ToLowerInvariant(), ct)
            ?? throw new NotFoundException(T("No account uses this email.", "Aucun compte n'utilise cet email."));
        if (other.Id == userId) throw new ValidationException(nameof(request.Email), T("This is your own account.", "C'est votre propre compte."));

        var mine = await links.ListAsync(userId, ct);
        var link = mine.Find(l => l.FromId == other.Id || l.ToId == other.Id);
        if (link is null)
        {
            if (mine.Count >= MaxLinks) throw new ConflictException(T($"You already have {MaxLinks} links. Remove one first.", $"Vous avez déjà {MaxLinks} liens. Retirez-en un d'abord."));
            link = new ProfileLink { FromId = userId, From = me, ToId = other.Id, To = other };
            links.Add(link);
        }
        else if (link.ToId == userId) link.AcceptedAt ??= Now;
        await unitOfWork.SaveChangesAsync(ct);
        return ToDto(link, userId);
    }

    public async Task<LinkDto> AcceptAsync(Guid userId, Guid id, CancellationToken ct)
    {
        // Only the one who was asked can say yes.
        var link = (await links.ListAsync(userId, ct)).Find(l => l.Id == id && l.ToId == userId) ?? throw Unknown();
        link.AcceptedAt ??= Now;
        await unitOfWork.SaveChangesAsync(ct);
        return ToDto(link, userId);
    }

    /// <summary>Refuses, takes back or ends it, from either side.</summary>
    public async Task RemoveAsync(Guid userId, Guid id, CancellationToken ct)
    {
        var mine = await links.ListAsync(userId, ct);
        var link = mine.Find(l => l.Id == id) ?? throw Unknown();
        // Two people who asked each other at the same moment have two.
        foreach (var one in mine.Where(l => Other(l, userId) == Other(link, userId))) links.Remove(one);
        await unitOfWork.SaveChangesAsync(ct);
    }

    public Task<bool> MayViewAsync(Guid viewer, Guid owner, CancellationToken ct) => links.AreLinkedAsync(viewer, owner, ct);

    private DateTime Now => clock.GetUtcNow().UtcDateTime;
    private static Guid Other(ProfileLink l, Guid userId) => l.FromId == userId ? l.ToId : l.FromId;
    private static NotFoundException Unknown() => new(T("Link not found.", "Lien introuvable."));

    private static LinkDto ToDto(ProfileLink l, Guid userId)
    {
        var other = (l.FromId == userId ? l.To : l.From)!;
        return new(l.Id, other.Id, other.DisplayName, other.Email,
            l.AcceptedAt is not null ? LinkStatus.Linked : l.FromId == userId ? LinkStatus.Sent : LinkStatus.Received);
    }
}
