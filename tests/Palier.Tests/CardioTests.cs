using Palier.Application.Catalog;
using Palier.Application.Dtos;
using Palier.Application.Planning;
using Palier.Application.Validators;
using Palier.Domain.Entities;

namespace Palier.Tests;

/// <summary>Calories of the machines. The app checks the same table in <c>app/test/cardio_test.dart</c>.</summary>
public class CardioTests
{
    [Fact]
    public void Calories_of_every_machine()
    {
        void Is(int kcal, string machine, CardioEffort e, decimal kg = 80) => Assert.Equal((machine, kcal), (machine, CardioEnergy.Kcal(machine, e, kg)));
        Is(106, "treadmill", new() { Minutes = 15, SpeedKmh = 5, InclinePercent = 4.5m });
        Is(0, "treadmill", new() { Minutes = 15, SpeedKmh = 5, InclinePercent = 4.5m, Kcal = 0 });
        Is(132, "treadmill", new() { Minutes = 15, SpeedKmh = 5, InclinePercent = 4.5m, Kcal = 132 });
        Is(421, "treadmill", new() { Minutes = 30, SpeedKmh = 10 });
        Is(421, "treadmill", new() { Minutes = 30, DistanceKm = 5 });
        Is(194, "treadmill", new() { Minutes = 20, SpeedKmh = 7, InclinePercent = 1 }, 90);
        Is(443, "incline-walk", new() { Minutes = 40, SpeedKmh = 5, InclinePercent = 12 }, 78);
        Is(220, "upright-bike", new() { Minutes = 30, Level = 5, Cadence = 70 });
        Is(260, "spin-bike", new() { Minutes = 30, Watts = 116.7m, Level = 9 });
        Is(177, "recumbent-bike", new() { Minutes = 30, Level = 4, Cadence = 65 });
        Is(170, "air-bike", new() { Minutes = 15, Cadence = 60 });
        Is(301, "elliptical", new() { Minutes = 30, Level = 7, Cadence = 70, InclinePercent = 5 });
        Is(283, "stair-climber", new() { Minutes = 20, Cadence = 60 });
        Is(283, "stair-climber", new() { Minutes = 20, Level = 5 });
        Is(270, "rowing-machine", new() { Minutes = 20, DistanceKm = 4.5m });
        Is(207, "rowing-machine", new() { Minutes = 20, Cadence = 27 }, 80);
        Is(187, "ski-machine", new() { Minutes = 20 });
    }

    [Theory]
    [InlineData("Tapis de course", "treadmill")]
    [InlineData("StairMaster", "stair-climber")]
    [InlineData("rameur", "rowing-machine")]
    [InlineData("velo elliptique", "elliptical")]
    [InlineData("bench press", null)]
    public void A_machine_is_known_by_its_usual_names(string said, string? slug) => Assert.Equal(slug, CardioCatalog.Match(said)?.Slug);

    [Fact]
    public void Impossible_efforts_are_refused()
    {
        bool Ok(string machine, CardioEffort e) => new SaveCardioRequestValidator().Validate(new SaveCardioRequest(new(2026, 3, 2), machine, e)).IsValid;
        Assert.True(Ok("treadmill", new() { Minutes = 15, SpeedKmh = 5, InclinePercent = 4.5m }));
        Assert.False(Ok("treadmill", new()));
        Assert.False(Ok("treadmill", new() { Minutes = 15, SpeedKmh = -1 }));
        Assert.False(Ok("trampoline", new() { Minutes = 15 }));
        var day = new SavePlanDayRequestValidator();
        Assert.False(day.Validate(new SavePlanDayRequest([])).IsValid);
        Assert.False(day.Validate(new SavePlanDayRequest([], [])).IsValid);
        Assert.True(day.Validate(new SavePlanDayRequest([], [new("treadmill", new() { Minutes = 15 }, 0)])).IsValid);
        Assert.False(day.Validate(new SavePlanDayRequest([], [new("treadmill", new(), 0)])).IsValid);
    }
}
