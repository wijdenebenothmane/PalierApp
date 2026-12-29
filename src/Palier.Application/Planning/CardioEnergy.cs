using Palier.Domain.Entities;

namespace Palier.Application.Planning;

/// <summary>
/// Calories of cardio, as MET x body weight x hours. Walking, running, pedalling against known watts and climbing stairs follow the
/// equations of the American College of Sports Medicine, rowing and skiing that of Concept2. A resistance level means something else on
/// every machine: there it is a guess around the values of the Compendium of Physical Activities.
/// The apps show the same number while one types: <c>core/cardio.dart</c> and <c>core/cardio.ts</c> follow this file line by line.
/// </summary>
public static class CardioEnergy
{
    /// <summary>For somebody whose weight Palier does not know.</summary>
    public const decimal UsualWeightKg = 70;

    public static int Kcal(string machine, CardioEffort e, decimal bodyWeightKg) =>
        (int)Math.Round((double)(e.Kcal ?? (decimal)Met(machine, e, (double)bodyWeightKg) * bodyWeightKg * e.Minutes / 60), MidpointRounding.AwayFromZero);

    public static double Met(string machine, CardioEffort e, double kg)
    {
        double? level = (double?)e.Level, cadence = (double?)e.Cadence, watts = (double?)e.Watts;
        var minutes = (double)e.Minutes;
        // A given cadence against the usual one.
        double Pace(double usual) => Math.Clamp((cadence ?? usual) / usual, 0.5, 1.6);
        double met;
        switch (machine)
        {
            case "treadmill" or "incline-walk":
                var speed = (double?)e.SpeedKmh ?? (e.DistanceKm is { } km ? (double)km * 60 / minutes : 5);
                double v = speed * 1000 / 60, grade = (double)(e.InclinePercent ?? 0) / 100;
                double walk = 0.1 * v + 1.8 * v * grade, run = 0.2 * v + 0.9 * v * grade;
                // People change from one to the other between 6 and 8 km/h.
                met = (walk + (run - walk) * Math.Clamp((speed - 6) / 2, 0, 1) + 3.5) / 3.5;
                break;
            case "elliptical":
                met = 1 + (3 + 0.3 * (level ?? 5) + 0.1 * (double)(e.InclinePercent ?? 0)) * Pace(60);
                break;
            case "stair-climber":
                // Steps of 20 cm. The stairs come down by themselves: nothing for the way back.
                met = (0.56 * (cadence ?? 20 + 8 * (level ?? 5)) + 3.5) / 3.5;
                break;
            case "rowing-machine" or "ski-machine":
                if (watts is null && e.DistanceKm is > 0) watts = 2.8 / Math.Pow(minutes * 60 / ((double)e.DistanceKm * 1000), 3);
                var usual = machine == "rowing-machine" ? 24 : 35;
                met = watts is { } w ? (3.4416 * w + 3.779 * kg) / kg : Math.Max(3, 7 + ((cadence ?? usual) - usual) * 0.25);
                break;
            default:
                met = watts is { } p ? (10.8 * p / kg + 7) / 3.5
                    : machine == "air-bike" ? Math.Max(3, 8.5 + ((cadence ?? 60) - 60) * 0.15)
                    : 1 + (2.5 + 0.4 * (level ?? 5)) * Pace(70) * (machine == "recumbent-bike" ? 0.9 : 1);
                break;
        }
        return Math.Clamp(met, 1, 25);
    }
}
