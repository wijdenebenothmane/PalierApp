using Palier.Application.Catalog;
using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Planning;
using Palier.Domain.Entities;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Services;

/// <summary>What was done on the cardio machines.</summary>
public sealed class CardioService(ICardioRepository cardio, IUnitOfWork unitOfWork, TrainingContextLoader loader)
{
    public async Task<CardioDto> ListAsync(Guid userId, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        return new([.. context.Cardio.OrderByDescending(e => e.Date).ThenByDescending(e => e.CreatedAt).Select(e => ToDto(e, context.BodyWeightKg))],
            context.BodyWeightKg, context.Schedule is not null);
    }

    /// <summary>Adds it, or replaces the one with this id.</summary>
    public async Task<CardioEntryDto> SaveAsync(Guid userId, Guid id, SaveCardioRequest request, CancellationToken ct)
    {
        var context = await loader.LoadAsync(userId, ct);
        WorkoutService.CheckDate(request.Date, context.Today);
        var entry = await cardio.GetAsync(id, ct);
        if (entry is not null && entry.UserId != userId) throw new NotFoundException(T("Not found.", "Introuvable."));
        if (entry is null) cardio.Add(entry = new() { Id = id, UserId = userId });
        else entry.UpdatedAt = DateTime.UtcNow;
        (entry.Date, entry.Machine, entry.Effort, entry.PlanCardioId) = (request.Date, request.Machine, request.Effort, request.PlanCardioId);
        entry.Note = string.IsNullOrWhiteSpace(request.Note) ? null : request.Note.Trim();
        await unitOfWork.SaveChangesAsync(ct);
        return ToDto(entry, context.BodyWeightKg);
    }

    /// <summary>Taking out what is already gone is fine: a device may ask twice.</summary>
    public async Task DeleteAsync(Guid userId, Guid id, CancellationToken ct)
    {
        if (await cardio.GetAsync(id, ct) is not { } entry || entry.UserId != userId) return;
        cardio.Remove(entry);
        await unitOfWork.SaveChangesAsync(ct);
    }

    public static string NameOf(string machine) => CardioCatalog.Find(machine)?.Name ?? machine;

    private static CardioEntryDto ToDto(CardioEntry e, decimal bodyWeightKg) =>
        new(e.Id, e.Date, e.Machine, e.Effort, e.Note, e.PlanCardioId, CardioEnergy.Kcal(e.Machine, e.Effort, bodyWeightKg));
}
