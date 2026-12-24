using Palier.Application.Parsing;

namespace Palier.Tests;

public class WorkoutTextParserTests
{
    /// <summary>The very first message this app was built for, line breaks lost in the paste.</summary>
    private const string OriginalMessage =
        "Lat pull down 60kg 10rep b 3 seriesLong pull b 40kg 3 series 1 repLat pullover b 10kgFace pull b 10kg";

    /// <summary>"Name: weight x reps x sets (; more groups)", with ? for what the text did not say.</summary>
    private static string Describe(string text) => string.Join(" | ", WorkoutTextParser.Parse(text).Select(e =>
        $"{e.Name}: " + string.Join("; ", e.Groups.Select(g =>
            (g.IsWarmup ? "warmup " : "") +
            $"{(g.Bodyweight ? "bw" : g.WeightKg?.ToString("0.##", System.Globalization.CultureInfo.InvariantCulture) ?? "?")}" +
            $" x {(g.Reps.Count == 0 ? "?" : string.Join(",", g.Reps))} x {g.Sets?.ToString() ?? "?"}" +
            (g.Rpe is { } r ? $" @{r.ToString("0.#", System.Globalization.CultureInfo.InvariantCulture)}" : "")))));

    [Fact]
    public void Reads_the_original_message() =>
        Assert.Equal("Lat pull down: 60 x 10 x 3 | Long pull: 40 x 1 x 3 | Lat pullover: 10 x ? x ? | Face pull: 10 x ? x ?",
            Describe(OriginalMessage));

    [Fact]
    public void Reads_it_dictated_without_capitals_or_breaks() =>
        Assert.Equal("Lat pull down: 60 x 10 x 3 | Long pull: 40 x 1 x 3 | Lat pullover: 10 x ? x ? | Face pull: 10 x ? x ?",
            Describe("lat pull down 60kg 10 rep b 3 series long pull b 40 kg 3 series 1 rep lat pullover b 10kg face pull b 10kg"));

    [Theory]
    // Shorthand
    [InlineData("Bench press 3x10 60kg", "Bench press: 60 x 10 x 3")]
    [InlineData("Bench press 60kg 3x10", "Bench press: 60 x 10 x 3")]
    [InlineData("Bench 60kg x 10 x 3", "Bench: 60 x 10 x 3")]
    [InlineData("Bench 60x10x3", "Bench: 60 x 10 x 3")]
    [InlineData("Squat 5x5x100", "Squat: 100 x 5 x 5")]
    [InlineData("Squat 100 5x5", "Squat: 100 x 5 x 5")]
    [InlineData("Bench 60 10 3", "Bench: 60 x 10 x 3")]
    [InlineData("Bench 60 10 10 8", "Bench: 60 x 10,10,8 x ?")]
    // One number per set
    [InlineData("Leg press 120kg 12,10,8 reps", "Leg press: 120 x 12,10,8 x ?")]
    [InlineData("Leg press 120kg 12/10/8", "Leg press: 120 x 12,10,8 x ?")]
    [InlineData("Curl 12kg 8-12 reps 3 sets", "Curl: 12 x 8 x 3")]
    // Several weights
    [InlineData("Bench press 60kg 10 reps, 70kg 8 reps, 80kg 6 reps", "Bench press: 60 x 10 x ?; 70 x 8 x ?; 80 x 6 x ?")]
    [InlineData("Squat 80kg 3x8 then 90kg 5 reps", "Squat: 80 x 8 x 3; 90 x 5 x ?")]
    [InlineData("Bench 60kg 10 reps 9 reps 8 reps", "Bench: 60 x 10 x ?; 60 x 9 x ?; 60 x 8 x ?")]
    [InlineData("Bench press warm up 40kg 10 reps then 60kg 3x10", "Bench press: warmup 40 x 10 x ?; 60 x 10 x 3")]
    // French
    [InlineData("Développé couché 62,5 kg 4 séries de 8", "Developpe couche: 62.5 x 8 x 4")]
    [InlineData("tirage vertical avec 55 kilos 3 séries de 12 répétitions", "Tirage vertical: 55 x 12 x 3")]
    [InlineData("souleve de terre 100kg 3x5", "Souleve de terre: 100 x 5 x 3")]
    // Spoken numbers
    [InlineData("lat pulldown sixty two point five kilos three sets of ten reps", "Lat pulldown: 62.5 x 10 x 3")]
    [InlineData("presse à cuisses quatre-vingt-dix kilos trois séries de douze", "Presse a cuisses: 90 x 12 x 3")]
    [InlineData("squat cent vingt kilos cinq reps", "Squat: 120 x 5 x ?")]
    [InlineData("squat soixante-dix-sept kg", "Squat: 77 x ? x ?")]
    // Bodyweight, pounds, effort, per side
    [InlineData("Pull-ups bodyweight 3x8", "Pull ups: bw x 8 x 3")]
    [InlineData("Tractions poids du corps 3 séries 8 reps", "Tractions: bw x 8 x 3")]
    [InlineData("Bench press 135 lbs 3x10", "Bench press: 61 x 10 x 3")]
    [InlineData("Squat 100kg 3x5 rpe 8", "Squat: 100 x 5 x 3 @8")]
    [InlineData("Dumbbell curl 2x12kg 3x10 each arm", "Dumbbell curl: 12 x 10 x 3")]
    [InlineData("One arm row 24kg 3x10", "Single arm row: 24 x 10 x 3")]
    // Names only
    [InlineData("Bench press\nSquat 100kg", "Bench press:  | Squat: 100 x ? x ?")]
    public void Reads_common_ways_of_saying_it(string text, string expected) => Assert.Equal(expected, Describe(text));

    [Fact]
    public void Reads_one_exercise_per_block() =>
        Assert.Equal("Lat pulldown: 60 x 10 x 3 | Face pull: 10 x 15 x 3",
            Describe("Lat pulldown\n60kg\n3x10\n\nFace pull\n10kg\n3x15"));

    [Theory]
    [InlineData("")]
    [InlineData(null)]
    [InlineData("60kg 3x10")]
    public void Returns_nothing_without_an_exercise(string? text) => Assert.Empty(WorkoutTextParser.Parse(text));
}
