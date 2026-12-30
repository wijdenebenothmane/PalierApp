using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Services;
using Palier.Infrastructure.Security;
using static Palier.Application.Localization.Lang;

namespace Palier.Api.Extensions;

/// <summary>
/// "X-Profile: id" reads the training of a linked account in place of one's own. Decided here once for every endpoint: only
/// those marked <see cref="Viewable"/> answer, and none of them changes anything.
/// </summary>
public static class ProfileView
{
    public const string Header = "X-Profile";

    private sealed class Mark;

    /// <summary>A linked account may read this.</summary>
    public static RouteHandlerBuilder Viewable(this RouteHandlerBuilder endpoint) => endpoint.WithMetadata(new Mark());

    /// <summary>After the authorization: it has to know who is asking.</summary>
    public static IApplicationBuilder UseProfileView(this IApplicationBuilder app) => app.Use(async (context, next) =>
    {
        if (context.Request.Headers.TryGetValue(Header, out var asked) && context.User.Identity?.IsAuthenticated == true)
        {
            var viewer = context.RequestServices.GetRequiredService<ICurrentUser>().RequireId();
            if (!Guid.TryParse(asked, out var owner) || owner != viewer)
            {
                if (context.GetEndpoint()?.Metadata.GetMetadata<Mark>() is null)
                    throw new ForbiddenException(T("Only they can change their profile.", "Cette personne est la seule à pouvoir modifier son profil."));
                if (!await context.RequestServices.GetRequiredService<LinkService>().MayViewAsync(viewer, owner, context.RequestAborted))
                    throw new ForbiddenException(T("Your accounts are not linked.", "Vos comptes ne sont pas liés."));
                context.Items[CurrentUser.ViewedKey] = owner;
            }
        }
        await next();
    });
}
