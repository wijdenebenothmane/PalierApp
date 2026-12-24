using Palier.Application.Dtos;
using Palier.Application.Progression;
using Palier.Application.Services;
using Palier.Domain.Entities;

namespace Palier.Tests;

public class RecordBookTests
{
    private static readonly Exercise LatPulldown = new() { NameEn = "Lat pulldown", NameFr = "Tirage vertical" };

    private static SessionPoint Session(int day, decimal weight, params int[] reps) =>
        new(new DateOnly(2026, 3, day), [.. reps.Select(r => new SetPoint(weight, r, false))]);

    [Fact]
    public void The_first_session_is_a_baseline() =>
        Assert.Empty(RecordBook.For(LatPulldown, [Session(1, 60, 10, 10)]));

    [Fact]
    public void Standing_records_leave_out_the_beaten_ones()
    {
        SessionPoint[] history = [Session(1, 50, 10), Session(3, 60, 8), Session(5, 60, 9), Session(8, 60, 11), Session(10, 65, 6)];

        Assert.Equal(4, RecordBook.For(LatPulldown, history).Count);
        var standing = RecordBook.Standing(LatPulldown, history).ToList();
        Assert.Collection(standing,
            r => { Assert.Equal(RecordKind.Weight, r.Kind); Assert.Equal(65, r.WeightKg); },
            r => { Assert.Equal(RecordKind.Reps, r.Kind); Assert.Equal((60, 11), (r.WeightKg, r.Reps)); });
    }

    [Fact]
    public void Assumed_sets_never_make_a_record()
    {
        var assumed = new SessionPoint(new DateOnly(2026, 3, 4), [new SetPoint(100, 10, true)]);
        Assert.Empty(RecordBook.For(LatPulldown, [Session(1, 60, 10), assumed]));
    }
}
