using Palier.Domain.Entities;

namespace Palier.Application.Dtos;

public sealed record CardioEntryDto(Guid Id, DateOnly Date, string Machine, CardioEffort Effort, string? Note, Guid? PlanCardioId, int Kcal);

/// <summary>Everything done on the machines, newest first: the apps find the records in it.</summary>
/// <param name="BodyWeightKg">What the calories are worked out from.</param>
/// <param name="WeightKnown">False when that is only a usual weight, because there is no plan to read it from.</param>
public sealed record CardioDto(IReadOnlyList<CardioEntryDto> Entries, decimal BodyWeightKg, bool WeightKnown);

public sealed record SaveCardioRequest(DateOnly Date, string Machine, CardioEffort Effort, string? Note = null, Guid? PlanCardioId = null);

/// <param name="At">Its place among the exercises and the cardio of the day, from 0.</param>
public sealed record PlanCardioInput(string Machine, CardioEffort Effort, int At);

public sealed record PlanCardioDto(Guid Id, string Machine, CardioEffort Effort, int At, int Kcal);

/// <summary>Cardio on one date.</summary>
/// <param name="PlanCardioId">Null when the plan did not ask for it.</param>
/// <param name="EntryId">Null while it is not done.</param>
/// <param name="Asked">What the plan says, null when it says nothing.</param>
/// <param name="Effort">What was done or, until then, what is asked.</param>
public sealed record PlannedCardioDto(Guid? PlanCardioId, Guid? EntryId, string Machine, CardioEffort? Asked, CardioEffort Effort, int At, int Kcal, string? Note, bool Skipped = false);
