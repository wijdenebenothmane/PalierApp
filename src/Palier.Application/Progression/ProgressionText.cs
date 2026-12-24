using Palier.Application.Localization;
using static Palier.Application.Localization.Lang;

namespace Palier.Application.Progression;

/// <summary>Says the decision in one or two sentences, for the app, Claude and the reminders.</summary>
public static class ProgressionText
{
    public static string Headline(ProgressionResult p) => p.Action switch
    {
        ProgressionAction.AddWeight when p.CurrentWeightKg == 0 =>
            T($"Add {Kg(p.NextWeightKg)} kg", $"Ajoutez {Kg(p.NextWeightKg)} kg"),
        ProgressionAction.AddWeight => T($"Go up to {Kg(p.NextWeightKg)} kg", $"Passez à {Kg(p.NextWeightKg)} kg"),
        ProgressionAction.AddReps when p.CurrentWeightKg == 0 => T($"Aim for {p.TargetRepsMin} reps", $"Visez {p.TargetRepsMin} reps"),
        ProgressionAction.AddReps =>
            T($"Stay at {Kg(p.NextWeightKg)} kg, aim for {p.TargetRepsMin} reps", $"Restez à {Kg(p.NextWeightKg)} kg, visez {p.TargetRepsMin} reps"),
        ProgressionAction.Deload => T($"Drop to {Kg(p.NextWeightKg)} kg and rebuild", $"Redescendez à {Kg(p.NextWeightKg)} kg et reconstruisez"),
        _ => T($"Restart at {Kg(p.NextWeightKg)} kg", $"Reprenez à {Kg(p.NextWeightKg)} kg")
    };

    public static string Reason(ProgressionResult p, ProgressionRules rules)
    {
        var weight = p.CurrentWeightKg == 0 ? T("bodyweight", "poids du corps") : $"{Kg(p.CurrentWeightKg)} kg";
        var days = p.DaysAtWeight;

        return p.Status switch
        {
            ProgressionStatus.Ready =>
                T($"Every set reached {rules.RepMax} reps at {weight}. You have earned the next step early.",
                  $"Toutes les séries ont atteint {rules.RepMax} reps à {weight}. Le palier suivant est mérité avant l'heure.") + Expect(p, rules),

            ProgressionStatus.Due when p.Action == ProgressionAction.AddWeight =>
                T($"{days} days at {weight}.", $"{days} jours à {weight}.") + Expect(p, rules),

            ProgressionStatus.Due when p.CurrentWeightKg == 0 =>
                T($"{days} days without adding reps. One more per set is the next step.",
                  $"{days} jours sans ajouter de reps. Une de plus par série, c'est le prochain palier."),

            ProgressionStatus.Due =>
                T($"{days} days at {weight}, but sets stop below {rules.RepMin} reps. Reach {rules.RepMin} before adding weight.",
                  $"{days} jours à {weight}, mais les séries s'arrêtent sous {rules.RepMin} reps. Atteignez {rules.RepMin} avant d'ajouter du poids."),

            ProgressionStatus.Stalled =>
                T($"{p.SessionsAtWeight} sessions at {weight} without gaining reps. A lighter week usually unlocks it.",
                  $"{p.SessionsAtWeight} séances à {weight} sans gagner de reps. Une semaine plus légère débloque souvent la situation."),

            ProgressionStatus.Comeback =>
                T($"Last trained {p.DaysSinceLast} days ago. Find your marks again before going heavier.",
                  $"Dernière séance il y a {p.DaysSinceLast} jours. Retrouvez vos repères avant de monter."),

            _ => BuildingReason(p, rules)
        };
    }

    private static string BuildingReason(ProgressionResult p, ProgressionRules rules)
    {
        var left = rules.ReviewDays - p.DaysAtWeight;
        return T($"Reach {rules.RepMax} reps on every set to go heavier early. Otherwise, review in {left} {(left == 1 ? "day" : "days")}.",
                 $"Atteignez {rules.RepMax} reps à chaque série pour monter plus tôt. Sinon, bilan dans {left} {(left == 1 ? "jour" : "jours")}.");
    }

    private static string Expect(ProgressionResult p, ProgressionRules rules)
    {
        if (p.CurrentWeightKg == 0) return "";
        if (p.BigJump)
            return " " + T("It is a big jump for this load: do the first set heavier, then finish at the current weight.",
                           "Le saut est grand pour cette charge : faites la première série plus lourd, puis finissez au poids actuel.");
        return p.ExpectedReps < rules.RepMin
            ? " " + T($"Expect around {p.ExpectedReps} reps at first, that is normal.", $"Attendez-vous à environ {p.ExpectedReps} reps au début, c'est normal.")
            : " " + T($"Expect around {p.ExpectedReps} reps.", $"Attendez-vous à environ {p.ExpectedReps} reps.");
    }
}
