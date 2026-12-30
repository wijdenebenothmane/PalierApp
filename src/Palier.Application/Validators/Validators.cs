using FluentValidation;
using Palier.Application.Catalog;
using Palier.Application.Dtos;
using Palier.Application.Localization;
using Palier.Application.Parsing;
using Palier.Domain.Entities;
using Palier.Domain.Enums;

namespace Palier.Application.Validators;

internal static class Rules
{
    public static IRuleBuilderOptions<T, string> Password<T>(this IRuleBuilder<T, string> rule) => rule
        .NotEmpty().MinimumLength(8).MaximumLength(128)
        .Matches("[A-Za-z]").WithMessage(_ => Lang.T("The password must contain a letter.", "Le mot de passe doit contenir une lettre."))
        .Matches("[0-9]").WithMessage(_ => Lang.T("The password must contain a digit.", "Le mot de passe doit contenir un chiffre."));

    /// <summary>Exercises are found by the letters and digits of their name.</summary>
    public static IRuleBuilderOptions<T, string> ExerciseName<T>(this IRuleBuilder<T, string> rule) => rule
        .NotEmpty().MaximumLength(80)
        .Must(n => n is null || TextNormalizer.NameTokens(n).Length > 0)
        .WithMessage(_ => Lang.T("Write the name with Latin letters or digits.", "Écrivez le nom avec des lettres latines ou des chiffres."));

    public static bool AreAliases(IReadOnlyList<string>? aliases) => aliases!.Count <= 20 && aliases.All(s => s is { Length: > 0 and <= 80 });

    public static bool AreSteps(IReadOnlyList<string>? steps) => steps!.Count <= 15 && steps.All(s => s is { Length: <= 400 });

    public static IRuleBuilderOptions<T, IReadOnlyList<PlanExerciseInput>> PlanExercises<T>(this IRuleBuilder<T, IReadOnlyList<PlanExerciseInput>> rule) => rule
        .Must(e => e.Count <= 20 && e.Select(x => x.ExerciseId).Distinct().Count() == e.Count)
        .WithMessage(_ => Lang.T("An exercise can be on a day only once, and a day has at most 20.", "Un exercice ne peut être qu'une fois dans un jour, et un jour en a 20 au maximum."))
        .Must(e => e.All(x => x.WeightsKg is { Count: >= 1 and <= 10 } && x.WeightsKg.All(w => w is >= 0 and <= 999) && x.Reps is >= 1 and <= 200 && x.StepKg is >= -50 and <= 50))
        .WithMessage(_ => Lang.T("Check the sets, reps and weights.", "Vérifiez les séries, les reps et les poids."));

    public static IRuleBuilderOptions<T, IEnumerable<PlanCardioInput>> PlanCardio<T>(this IRuleBuilder<T, IReadOnlyList<PlanCardioInput>> rule) => rule
        .Must(c => c.Count <= 10).WithMessage(_ => Lang.T("A day has at most 10 cardio machines.", "Un jour a 10 machines de cardio au maximum."))
        .ForEach(c => c.ChildRules(c =>
        {
            c.RuleFor(x => x.Machine).CardioMachine();
            c.RuleFor(x => x.Effort).CardioEffort();
            c.RuleFor(x => x.At).InclusiveBetween(0, 50);
        }));

    public static IRuleBuilderOptions<T, CardioEffort> CardioEffort<T>(this IRuleBuilder<T, CardioEffort> rule) => rule
        .Must(e => e is { Minutes: >= 0.5m and <= 600 } &&
                   In(e.SpeedKmh, 60) && In(e.InclinePercent, 40) && In(e.Level, 50) && In(e.Cadence, 300) && In(e.Watts, 2000) &&
                   In(e.DistanceKm, 300) && In(e.Floors, 1000) && In(e.HeartRate, 250) && In(e.Kcal, 9999))
        .WithMessage(_ => Lang.T("Check the time and the settings of the machine.", "Vérifiez la durée et les réglages de la machine."));

    public static IRuleBuilderOptions<T, string> CardioMachine<T>(this IRuleBuilder<T, string> rule) => rule
        .Must(m => m is not null && CardioCatalog.Find(m) is not null).WithMessage(_ => Lang.T("Unknown machine.", "Machine inconnue."));

    private static bool In(decimal? value, decimal most) => value is null || value >= 0 && value <= most;

    public static bool IsTimeZone(string? id) => id is not null && TimeZoneInfo.TryFindSystemTimeZoneById(id, out _);
}

public sealed class RegisterRequestValidator : AbstractValidator<RegisterRequest>
{
    public RegisterRequestValidator()
    {
        RuleFor(x => x.Email).NotEmpty().EmailAddress().MaximumLength(256);
        RuleFor(x => x.Password).Password();
        RuleFor(x => x.DisplayName).NotEmpty().MaximumLength(100);
        RuleFor(x => x.Language).Must(Lang.IsSupported).When(x => x.Language is not null);
    }
}

public sealed class LoginRequestValidator : AbstractValidator<LoginRequest>
{
    public LoginRequestValidator()
    {
        RuleFor(x => x.Email).NotEmpty();
        RuleFor(x => x.Password).NotEmpty();
    }
}

public sealed class LinkRequestValidator : AbstractValidator<LinkRequest>
{
    public LinkRequestValidator() => RuleFor(x => x.Email).NotEmpty().EmailAddress().MaximumLength(256);
}

public sealed class RefreshRequestValidator : AbstractValidator<RefreshRequest>
{
    public RefreshRequestValidator() => RuleFor(x => x.RefreshToken).NotEmpty();
}

public sealed class ChangePasswordRequestValidator : AbstractValidator<ChangePasswordRequest>
{
    public ChangePasswordRequestValidator()
    {
        RuleFor(x => x.CurrentPassword).NotEmpty();
        RuleFor(x => x.NewPassword).Password();
    }
}

public sealed class UpdateProfileRequestValidator : AbstractValidator<UpdateProfileRequest>
{
    public UpdateProfileRequestValidator()
    {
        RuleFor(x => x.DisplayName!).NotEmpty().MaximumLength(100).When(x => x.DisplayName is not null);
        RuleFor(x => x.Language).Must(Lang.IsSupported).When(x => x.Language is not null);
        RuleFor(x => x.ReviewDays).InclusiveBetween(3, 90);
        RuleFor(x => x.WeeklySessionsGoal).InclusiveBetween(1, 7);
        RuleFor(x => x.NotifyHour).InclusiveBetween(0, 23);
        RuleFor(x => x.TimeZone).Must(Rules.IsTimeZone).When(x => x.TimeZone is not null)
            .WithMessage(_ => Lang.T("Unknown time zone.", "Fuseau horaire inconnu."));
    }
}

public sealed class CreateApiKeyRequestValidator : AbstractValidator<CreateApiKeyRequest>
{
    public CreateApiKeyRequestValidator()
    {
        RuleFor(x => x.Name).NotEmpty().MaximumLength(60);
        RuleFor(x => x.ExpiresInDays).InclusiveBetween(1, 365).When(x => x.ExpiresInDays.HasValue);
    }
}

public sealed class OwnExerciseRequestValidator : AbstractValidator<OwnExerciseRequest>
{
    public OwnExerciseRequestValidator()
    {
        RuleFor(x => x.Name).ExerciseName();
        RuleFor(x => x.Muscle).IsInEnum();
        RuleFor(x => x.Equipment).IsInEnum();
    }
}

public sealed class CreateExerciseRequestValidator : AbstractValidator<CreateExerciseRequest>
{
    public CreateExerciseRequestValidator()
    {
        RuleFor(x => x.Name).ExerciseName();
        RuleFor(x => x.Muscle).IsInEnum();
        RuleForEach(x => x.SecondaryMuscles).IsInEnum();
        RuleFor(x => x.Equipment).IsInEnum();
        RuleFor(x => x.RepMin).InclusiveBetween(1, 50);
        RuleFor(x => x.RepMax).InclusiveBetween(1, 100);
        RuleFor(x => x.StepKg).InclusiveBetween(0.25m, 50);
        RuleFor(x => x.Note).MaximumLength(300);
        RuleFor(x => x.Aliases).Must(Rules.AreAliases).When(x => x.Aliases is not null);
        RuleFor(x => x.OtherName!).ExerciseName().When(x => x.OtherName is not null);
        RuleFor(x => x.LibraryId).MaximumLength(10);
        RuleFor(x => x.HowToEn).Must(Rules.AreSteps).When(x => x.HowToEn is not null);
        RuleFor(x => x.HowToFr).Must(Rules.AreSteps).When(x => x.HowToFr is not null);
    }
}

public sealed class UpdateExerciseRequestValidator : AbstractValidator<UpdateExerciseRequest>
{
    public UpdateExerciseRequestValidator()
    {
        RuleFor(x => x.Name!).ExerciseName().When(x => x.Name is not null);
        RuleFor(x => x.Muscle).IsInEnum();
        RuleForEach(x => x.SecondaryMuscles).IsInEnum();
        RuleFor(x => x.Equipment).IsInEnum();
        RuleFor(x => x.RepMin).InclusiveBetween(1, 50);
        RuleFor(x => x.RepMax).InclusiveBetween(1, 100);
        RuleFor(x => x.StepKg).InclusiveBetween(0.25m, 50);
        RuleFor(x => x.ReviewDays).InclusiveBetween(3, 90);
        RuleFor(x => x.Note).MaximumLength(300);
        RuleFor(x => x.Aliases).Must(Rules.AreAliases).When(x => x.Aliases is not null);
        RuleFor(x => x.OtherName!).ExerciseName().When(x => x.OtherName is not null);
        RuleFor(x => x.LibraryId).MaximumLength(10);
        RuleFor(x => x.HowToEn).Must(Rules.AreSteps).When(x => x.HowToEn is not null);
        RuleFor(x => x.HowToFr).Must(Rules.AreSteps).When(x => x.HowToFr is not null);
    }
}

public sealed class SaveWorkoutRequestValidator : AbstractValidator<SaveWorkoutRequest>
{
    public SaveWorkoutRequestValidator()
    {
        RuleFor(x => x.Title).MaximumLength(80);
        RuleFor(x => x.Notes).MaximumLength(1000);
        RuleFor(x => x.Exercises).NotNull().Must(e => e.Count <= 40);
        RuleForEach(x => x.Exercises).ChildRules(e =>
        {
            e.RuleFor(x => x.Note).MaximumLength(300);
            e.RuleFor(x => x.Sets).NotEmpty().Must(s => s.Count <= 30);
            e.RuleForEach(x => x.Sets).SetValidator(new SetDtoValidator());
        });
    }
}

public sealed class SetDtoValidator : AbstractValidator<SetDto>
{
    public SetDtoValidator()
    {
        RuleFor(x => x.WeightKg).InclusiveBetween(0, 999);
        RuleFor(x => x.Reps).InclusiveBetween(1, 200);
        RuleFor(x => x.Rpe).InclusiveBetween(1, 10);
    }
}

public sealed class LogWorkoutRequestValidator : AbstractValidator<LogWorkoutRequest>
{
    public LogWorkoutRequestValidator()
    {
        RuleFor(x => x.Text).MaximumLength(5000);
        RuleFor(x => x.Title).MaximumLength(80);
        RuleFor(x => x.Notes).MaximumLength(1000);
        RuleFor(x => x).Must(x => !string.IsNullOrWhiteSpace(x.Text) || x.Items is { Count: > 0 })
            .OverridePropertyName("Text")
            .WithMessage(_ => Lang.T("Say or type at least one exercise.", "Dites ou écrivez au moins un exercice."));
        RuleFor(x => x.Items).Must(i => i!.Count <= 40).When(x => x.Items is not null);
        RuleForEach(x => x.Items).ChildRules(i =>
        {
            i.RuleFor(x => x).Must(x => x.ExerciseId is not null || !string.IsNullOrWhiteSpace(x.Name)).OverridePropertyName("Name")
                .WithMessage(_ => Lang.T("Every item needs an exercise name.", "Chaque ligne a besoin d'un nom d'exercice."));
            i.RuleFor(x => x.Name).MaximumLength(80);
            i.RuleFor(x => x.Note).MaximumLength(300);
            i.RuleFor(x => x.Sets).NotNull().Must(s => s.Count <= 30);
            i.RuleForEach(x => x.Sets).ChildRules(s =>
            {
                s.RuleFor(x => x.WeightKg).InclusiveBetween(0, 999);
                s.RuleFor(x => x.Reps).InclusiveBetween(1, 200);
                s.RuleFor(x => x.Count).InclusiveBetween(1, 20);
                s.RuleFor(x => x.Rpe).InclusiveBetween(1, 10);
            });
        });
    }
}

public sealed class PlanRequestValidator : AbstractValidator<PlanRequest>
{
    public PlanRequestValidator()
    {
        RuleFor(x => x.Routine).IsInEnum();
        RuleFor(x => x.Level).IsInEnum();
        RuleFor(x => x.Sets).InclusiveBetween(1, 10);
        RuleFor(x => x.Reps).InclusiveBetween(1, 50);
        RuleFor(x => x.RestSeconds).InclusiveBetween(0, 600);
        RuleFor(x => x.RepPauseSeconds).InclusiveBetween(0, 30);
        RuleFor(x => x.BodyWeightKg).InclusiveBetween(30, 300);
        RuleFor(x => x.StepWeeks).InclusiveBetween(1, 12);
        RuleFor(x => x.Weeks).InclusiveBetween(4, 104);
        RuleFor(x => x.ExerciseIds).Must(e => e!.Count <= 300).When(x => x.ExerciseIds is not null);
        RuleFor(x => x.Days).NotEmpty().Must(d => d.Count <= 7 && d.Select(x => x.Weekday).Distinct().Count() == d.Count)
            .WithMessage(_ => Lang.T("Choose between one and seven different days.", "Choisissez entre un et sept jours différents."));
        RuleForEach(x => x.Days).SetValidator(new PlanDayInputValidator());
    }
}

public sealed class PlanDayInputValidator : AbstractValidator<PlanDayInput>
{
    public PlanDayInputValidator()
    {
        RuleFor(x => x.Weekday).IsInEnum();
        RuleFor(x => x.Focus).IsInEnum();
        RuleFor(x => x.Muscles).NotEmpty().Must(m => m.Count <= Enum.GetValues<Muscle>().Length)
            .WithMessage(_ => Lang.T("Every day needs at least one muscle.", "Chaque jour a besoin d'au moins un muscle."));
        RuleForEach(x => x.Muscles).IsInEnum();
        RuleFor(x => x.Exercises!).PlanExercises().When(x => x.Exercises is not null);
        RuleFor(x => x.ExerciseIds).Must(e => e!.Count <= 20).When(x => x.ExerciseIds is not null);
        RuleFor(x => x.Cardio!).PlanCardio().When(x => x.Cardio is not null);
    }
}

public sealed class SavePlanDayRequestValidator : AbstractValidator<SavePlanDayRequest>
{
    public SavePlanDayRequestValidator()
    {
        RuleFor(x => x.Exercises).NotNull().PlanExercises();
        RuleFor(x => x.Exercises).NotEmpty()
            .WithMessage(_ => Lang.T("Keep at least one exercise on this day.", "Gardez au moins un exercice ce jour-là."))
            .When(x => x.Cardio is not { Count: > 0 });
        RuleFor(x => x.Cardio!).PlanCardio().When(x => x.Cardio is not null);
    }
}

public sealed class SaveSessionRequestValidator : AbstractValidator<SaveSessionRequest>
{
    public SaveSessionRequestValidator()
    {
        RuleFor(x => x.Exercises).NotNull().PlanExercises();
        RuleFor(x => x.Exercises).NotEmpty()
            .WithMessage(_ => Lang.T("A session needs an exercise or cardio. For none at all, make it a rest day.", "Une séance a besoin d'un exercice ou de cardio. Sinon, faites-en un jour de repos."))
            .When(x => x.Cardio is not { Count: > 0 });
        RuleFor(x => x.Cardio!).PlanCardio().When(x => x.Cardio is not null);
        RuleFor(x => x.Focus).IsInEnum();
    }
}

public sealed class UpdatePlanRequestValidator : AbstractValidator<UpdatePlanRequest>
{
    public UpdatePlanRequestValidator()
    {
        RuleFor(x => x.Weeks).InclusiveBetween(4, 104);
        RuleFor(x => x.StepWeeks).InclusiveBetween(1, 12);
        RuleFor(x => x.RestSeconds).InclusiveBetween(0, 600);
        RuleFor(x => x.RepPauseSeconds).InclusiveBetween(0, 30);
        RuleFor(x => x.BodyWeightKg).InclusiveBetween(30, 300);
    }
}

public sealed class MovePlanDayRequestValidator : AbstractValidator<MovePlanDayRequest>
{
    public MovePlanDayRequestValidator() => RuleFor(x => x.To).IsInEnum();
}

public sealed class MoveSessionRequestValidator : AbstractValidator<MoveSessionRequest>
{
    public MoveSessionRequestValidator()
    {
        RuleFor(x => x.Focus).IsInEnum();
        RuleFor(x => x.PlanDay).IsInEnum();
    }
}

public sealed class SaveCardioRequestValidator : AbstractValidator<SaveCardioRequest>
{
    public SaveCardioRequestValidator()
    {
        RuleFor(x => x.Machine).CardioMachine();
        RuleFor(x => x.Effort).CardioEffort();
        RuleFor(x => x.Note).MaximumLength(300);
    }
}

public sealed class TickRequestValidator : AbstractValidator<TickRequest>
{
    public TickRequestValidator()
    {
        RuleFor(x => x.Exercises).NotEmpty().Must(e => e.Count <= 40);
        RuleForEach(x => x.Exercises).ChildRules(e =>
        {
            e.RuleFor(x => x.Sets).NotNull().Must(s => s.Count <= 30);
            e.RuleForEach(x => x.Sets).ChildRules(s =>
            {
                s.RuleFor(x => x.WeightKg).InclusiveBetween(0, 999);
                s.RuleFor(x => x.Reps).InclusiveBetween(1, 200);
            });
        });
    }
}

public sealed class PushSubscriptionRequestValidator : AbstractValidator<PushSubscriptionRequest>
{
    public PushSubscriptionRequestValidator()
    {
        // The server will POST to this address, so only accept real public https push services.
        RuleFor(x => x.Endpoint).NotEmpty().MaximumLength(1000).Must(IsPushService)
            .WithMessage(_ => Lang.T("Unknown push service.", "Service de notifications inconnu."));
        RuleFor(x => x.P256dh).NotEmpty().MaximumLength(200);
        RuleFor(x => x.Auth).NotEmpty().MaximumLength(100);
    }

    private static readonly string[] Hosts =
        [".googleapis.com", ".push.services.mozilla.com", ".notify.windows.com", ".push.apple.com"];

    private static bool IsPushService(string endpoint) =>
        Uri.TryCreate(endpoint, UriKind.Absolute, out var uri) && uri.Scheme == Uri.UriSchemeHttps && uri.IsDefaultPort &&
        Hosts.Any(h => uri.Host.EndsWith(h, StringComparison.OrdinalIgnoreCase));
}
