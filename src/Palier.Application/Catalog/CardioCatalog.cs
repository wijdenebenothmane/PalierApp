using Palier.Application.Localization;
using Palier.Application.Parsing;

namespace Palier.Application.Catalog;

public sealed record CardioMachine(string Slug, string NameEn, string NameFr, params string[] Aliases)
{
    public string Name => Lang.T(NameEn, NameFr);
}

/// <summary>The cardio machines. The apps have the same list in <c>core/cardio</c>, with the settings of each.</summary>
public static class CardioCatalog
{
    public static readonly IReadOnlyList<CardioMachine> All =
    [
        new("treadmill", "Treadmill", "Tapis de course", "tapis", "running", "course", "run"),
        new("incline-walk", "Incline walk", "Marche inclinée", "walk", "walking", "marche", "marche en pente"),
        new("upright-bike", "Upright bike", "Vélo droit", "bike", "velo", "velo d'appartement", "cycling"),
        new("spin-bike", "Spin bike", "Vélo de spinning", "spinning", "velo spinning"),
        new("recumbent-bike", "Recumbent bike", "Vélo semi-allongé", "velo allonge"),
        new("air-bike", "Air bike", "Vélo à air", "assault bike", "echo bike"),
        new("elliptical", "Elliptical", "Vélo elliptique", "elliptique", "cross trainer"),
        new("stair-climber", "Stair climber", "Simulateur d'escalier", "stairmaster", "stairs", "escalier", "escaliers"),
        new("rowing-machine", "Rowing machine", "Rameur", "rower", "rowing", "erg"),
        new("ski-machine", "Ski machine", "Machine de ski", "ski erg", "skierg", "ski")
    ];

    public static CardioMachine? Find(string slug) => All.FirstOrDefault(m => m.Slug == slug);

    /// <summary>From its slug or what people call it.</summary>
    public static CardioMachine? Match(string said)
    {
        var key = Key(said);
        return All.FirstOrDefault(m => new[] { m.Slug, m.NameEn, m.NameFr }.Concat(m.Aliases).Any(n => Key(n) == key));
        static string Key(string s) => string.Concat(TextNormalizer.Fold(s).Where(char.IsLetterOrDigit));
    }
}
