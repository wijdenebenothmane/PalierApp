using Palier.Application.Catalog;
using Palier.Application.Parsing;

namespace Palier.Tests;

public class ExerciseMatcherTests
{
    private static readonly ExerciseMatcher Matcher = new(ExerciseCatalog.All);

    [Theory]
    [InlineData("Lat pull down", "lat-pulldown")]
    [InlineData("Long pull", "seated-cable-row")]
    [InlineData("Lat pullover", "lat-pullover")]
    [InlineData("Face pull", "face-pull")]
    [InlineData("facepulls", "face-pull")]
    [InlineData("bench", "bench-press")]
    [InlineData("bench pres", "bench-press")]
    [InlineData("press bench incline", "incline-bench-press")]
    [InlineData("Développé couché haltères", "dumbbell-bench-press")]
    [InlineData("developpe couche", "bench-press")]
    [InlineData("db curl", "dumbbell-curl")]
    [InlineData("Souleve de terre roumain", "romanian-deadlift")]
    [InlineData("leg extention", "leg-extension")]
    [InlineData("single arm row", "dumbbell-row")]
    [InlineData("lateral raises", "lateral-raise")]
    [InlineData("triceps push down", "triceps-pushdown")]
    [InlineData("presse a cuisses", "leg-press")]
    public void Finds_the_exercise(string said, string slug) => Assert.Equal(slug, Matcher.Best(said)?.Exercise.Slug);

    [Theory]
    [InlineData("underwater basket weaving")]
    [InlineData("machine bleue du fond")]
    public void Does_not_guess_when_nothing_is_close(string said) => Assert.Null(Matcher.Best(said));

    [Fact]
    public void The_users_own_words_win()
    {
        var hack = ExerciseCatalog.IdFor("hack-squat");
        var matcher = new ExerciseMatcher(ExerciseCatalog.All, new Dictionary<Guid, string[]> { [hack] = ["squat"] });
        Assert.Equal("hack-squat", matcher.Best("squat")?.Exercise.Slug);
    }

    [Fact]
    public void No_name_or_alias_points_to_two_exercises()
    {
        var clashes = ExerciseCatalog.All
            .SelectMany(e => e.Aliases.Append(e.NameEn).Append(e.NameFr)
                .Select(a => string.Concat(TextNormalizer.NameTokens(a))).Distinct().Select(key => (key, e.Slug)))
            .GroupBy(x => x.key).Where(g => g.Select(x => x.Slug).Distinct().Count() > 1)
            .Select(g => $"{g.Key}: {string.Join(", ", g.Select(x => x.Slug))}");
        Assert.Empty(clashes);
    }
}
