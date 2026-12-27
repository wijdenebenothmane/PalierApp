using FluentValidation;
using Palier.Application.Dtos;
using Palier.Application.Localization;
using Palier.Application.Parsing;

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
