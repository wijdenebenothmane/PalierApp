using System.Buffers.Binary;
using System.Security.Cryptography;
using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Domain.Entities;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

/// <summary>The 3D figure an account brought for the guide. It follows its owner to every device, and nobody else ever gets it.</summary>
public sealed class FigureService(IUserRepository users, IFigureRepository figures, IUnitOfWork unitOfWork, TimeProvider clock, Admins admins)
{
    /// <summary>The app refuses larger ones too (actor.dart).</summary>
    public const int MaxBytes = 5 << 20;

    public async Task<byte[]> GetAsync(Guid userId, CancellationToken ct) =>
        (await figures.GetAsync(userId, ct))?.File ?? throw new NotFoundException(T("There is no figure.", "Il n'y a pas de personnage."));

    /// <summary>Takes the place of the figure before.</summary>
    public async Task<UserDto> KeepAsync(Guid userId, Stream body, CancellationToken ct)
    {
        var file = await ReadAsync(body, ct);
        var user = await users.GetAsync(userId, ct) ?? throw new UnauthorizedException();
        var figure = await figures.GetAsync(userId, ct);
        if (figure is null) figures.Add(figure = new Figure { UserId = userId });
        figure.File = file;
        figure.UpdatedAt = clock.GetUtcNow().UtcDateTime;
        user.FigureVersion = Convert.ToHexStringLower(SHA256.HashData(file))[..16];
        await unitOfWork.SaveChangesAsync(ct);
        return AccountService.ToDto(user, admins);
    }

    public async Task<UserDto> DropAsync(Guid userId, CancellationToken ct)
    {
        var user = await users.GetAsync(userId, ct) ?? throw new UnauthorizedException();
        if (await figures.GetAsync(userId, ct) is { } figure) figures.Remove(figure);
        user.FigureVersion = null;
        await unitOfWork.SaveChangesAsync(ct);
        return AccountService.ToDto(user, admins);
    }

    /// <summary>The app has looked at every part of the file. Here only its beginning is checked, so that this is no store for anything else.</summary>
    private static async Task<byte[]> ReadAsync(Stream body, CancellationToken ct)
    {
        using var read = new MemoryStream();
        var part = new byte[81920];
        for (int n; (n = await body.ReadAsync(part, ct)) > 0;)
        {
            if (read.Length + n > MaxBytes) throw new ValidationException("file", T("The file is larger than 5 MB.", "Le fichier dépasse 5 Mo."));
            read.Write(part, 0, n);
        }
        var file = read.ToArray();
        if (file.Length < 8 || !file.AsSpan(0, 4).SequenceEqual("PLOF"u8) || BinaryPrimitives.ReadUInt32LittleEndian(file.AsSpan(4)) > file.Length - 8)
            throw new ValidationException("file", T("This is not a .palier figure.", "Ce n'est pas un personnage .palier."));
        return file;
    }
}
