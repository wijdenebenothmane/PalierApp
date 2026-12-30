using Palier.Api.Extensions;
using Palier.Application.Dtos;
using Palier.Application.Interfaces;
using Palier.Application.Services;
using Palier.Domain.Enums;

namespace Palier.Api.Endpoints;

public static class TrainingEndpoints
{
    public static void MapTrainingEndpoints(this IEndpointRouteBuilder app)
    {
        var api = app.MapGroup("/api").RequireAuthorization();

        api.MapGet("/board", (ProgressService s, ICurrentUser u, CancellationToken ct) => s.GetBoardAsync(u.RequireId(), ct)).Viewable()
            .WithTags("Progress").WithSummary("What to lift next, most urgent first.");
        api.MapGet("/stats", (ProgressService s, ICurrentUser u, CancellationToken ct, int weeks = 12) => s.GetStatsAsync(u.RequireId(), weeks, ct)).Viewable()
            .WithTags("Progress");

        var workouts = api.MapGroup("/workouts").WithTags("Workouts");
        workouts.MapGet("/", (DateOnly from, DateOnly to, WorkoutService s, ICurrentUser u, CancellationToken ct) => s.ListAsync(u.RequireId(), from, to, ct)).Viewable();
        workouts.MapGet("/{date}", async (DateOnly date, WorkoutService s, ICurrentUser u, CancellationToken ct) =>
            await s.GetAsync(u.RequireId(), date, ct) is { } w ? Results.Ok(w) : Results.NotFound()).Viewable().Produces<WorkoutDto>();
        workouts.MapPost("/preview", (LogWorkoutRequest r, WorkoutService s, ICurrentUser u, CancellationToken ct) =>
                s.LogAsync(u.RequireId(), r, WorkoutSource.App, save: false, ct))
            .Validate<LogWorkoutRequest>().WithSummary("Reads the text and shows what would be saved.");
        workouts.MapPost("/log", (LogWorkoutRequest r, WorkoutService s, ICurrentUser u, CancellationToken ct) =>
                s.LogAsync(u.RequireId(), r, WorkoutSource.App, save: true, ct))
            .Validate<LogWorkoutRequest>().WithSummary("Adds exercises to a day, from text or structured items.");
        workouts.MapPut("/{date}", async (DateOnly date, SaveWorkoutRequest r, WorkoutService s, ICurrentUser u, CancellationToken ct) =>
                await s.SaveAsync(u.RequireId(), date, r, ct) is { } w ? Results.Ok(w) : Results.NoContent())
            .Validate<SaveWorkoutRequest>().Produces<WorkoutDto>().WithSummary("Replaces a whole day. An empty list deletes it.");
        workouts.MapDelete("/{date}", async (DateOnly date, WorkoutService s, ICurrentUser u, CancellationToken ct) =>
        {
            await s.DeleteAsync(u.RequireId(), date, ct);
            return Results.NoContent();
        });

        var plan = api.MapGroup("/plan").WithTags("Plan");
        plan.MapGet("/", async (PlanService s, ICurrentUser u, CancellationToken ct) =>
            await s.GetAsync(u.RequireId(), ct) is { } p ? Results.Ok(p) : Results.NoContent()).Viewable().Produces<PlanDto>().WithSummary("The training plan, with every session from first to last.");
        plan.MapPost("/draft", (PlanRequest r, PlanService s, ICurrentUser u, CancellationToken ct) => s.DraftAsync(u.RequireId(), r, ct))
            .Validate<PlanRequest>().WithSummary("Proposes exercises and weights, without saving anything.");
        plan.MapPost("/", (PlanRequest r, PlanService s, ICurrentUser u, CancellationToken ct) => s.CreateAsync(u.RequireId(), r, ct))
            .Validate<PlanRequest>().WithSummary("Starts a plan, in place of the one before.");
        plan.MapDelete("/", async (PlanService s, ICurrentUser u, CancellationToken ct) =>
        {
            await s.DeleteAsync(u.RequireId(), ct);
            return Results.NoContent();
        });
        plan.MapGet("/dates", (DateOnly from, DateOnly to, PlanService s, ICurrentUser u, CancellationToken ct) => s.ListDatesAsync(u.RequireId(), from, to, ct)).Viewable()
            .WithSummary("What each day asks for and what was done.");
        plan.MapPut("/dates/{date}", (DateOnly date, TickRequest r, PlanService s, ICurrentUser u, CancellationToken ct) => s.TickAsync(u.RequireId(), date, r, ct))
            .Validate<TickRequest>().WithSummary("Ticks sets off. They become part of that day's workout.");
        plan.MapPut("/dates/{date}/session", (DateOnly date, SaveSessionRequest r, PlanService s, ICurrentUser u, CancellationToken ct) => s.SaveSessionAsync(u.RequireId(), date, r, ct))
            .Validate<SaveSessionRequest>().WithSummary("Gives one date a session of its own. The fixed week and what was logged stay as they are.");
        plan.MapDelete("/dates/{date}/session", (DateOnly date, PlanService s, ICurrentUser u, CancellationToken ct) => s.ResetSessionAsync(u.RequireId(), date, ct))
            .WithSummary("Gives a date back what the fixed week has for it.");
        plan.MapPost("/dates/{date}/move", (DateOnly date, MoveSessionRequest r, PlanService s, ICurrentUser u, CancellationToken ct) => s.AdjustAsync(u.RequireId(), date, r.Focus, r.PlanDay, r.Rest, ct))
            .Validate<MoveSessionRequest>().WithSummary("Puts another session of the plan, or rest, on a date. The one that was there takes the free place that week.");
        plan.MapPost("/dates/{date}/close", (DateOnly date, CloseSessionRequest r, PlanService s, ICurrentUser u, CancellationToken ct) =>
                s.CloseAsync(u.RequireId(), date, r.Exercises ?? [], r.Machines ?? [], r.Reopen, ct))
            .WithSummary("Calls a day finished without all of it, or takes that back.");
        plan.MapPatch("/", (UpdatePlanRequest r, PlanService s, ICurrentUser u, CancellationToken ct) => s.UpdateAsync(u.RequireId(), r, ct))
            .Validate<UpdatePlanRequest>().WithSummary("Changes the length, the rests, the body weight or how often weights climb.");
        plan.MapPost("/days", (PlanDayInput r, PlanService s, ICurrentUser u, CancellationToken ct) => s.AddDayAsync(u.RequireId(), r, ct))
            .Validate<PlanDayInput>().WithSummary("Adds a session to the fixed week.");
        plan.MapDelete("/days/{weekday}", async (string weekday, PlanService s, ICurrentUser u, CancellationToken ct) =>
            Weekday(weekday) is { } day ? Results.Ok(await s.RemoveDayAsync(u.RequireId(), day, ct)) : Results.NotFound())
            .Produces<PlanDto>().WithSummary("Takes a session out of the fixed week. Past ones stay.");
        plan.MapPost("/days/{weekday}/move", async (string weekday, MovePlanDayRequest r, PlanService s, ICurrentUser u, CancellationToken ct) =>
            Weekday(weekday) is { } day ? Results.Ok(await s.MoveDayAsync(u.RequireId(), day, r.To, ct)) : Results.NotFound())
            .Validate<MovePlanDayRequest>().Produces<PlanDto>().WithSummary("Moves a session of the fixed week to another weekday, or swaps the two.");
        plan.MapPut("/days/{weekday}", async (string weekday, SavePlanDayRequest r, PlanService s, ICurrentUser u, CancellationToken ct) =>
                Weekday(weekday) is { } day ? Results.Ok(await s.SaveDayAsync(u.RequireId(), day, r, ct)) : Results.NotFound())
            .Validate<SavePlanDayRequest>().Produces<PlanDto>().WithSummary("Changes the exercises of a weekday from its next session on.");

        var exercises = api.MapGroup("/exercises").WithTags("Exercises");
        exercises.MapGet("/", (ExerciseService s, ICurrentUser u, CancellationToken ct, string? search = null) => s.ListAsync(u.RequireId(), search, ct)).Viewable();
        exercises.MapPost("/", (CreateExerciseRequest r, ExerciseService s, ICurrentUser u, CancellationToken ct) => s.CreateAsync(u.RequireId(), r, ct))
            .Validate<CreateExerciseRequest>();
        exercises.MapPost("/own", (OwnExerciseRequest r, ExerciseService s, ICurrentUser u, CancellationToken ct) => s.AddOwnAsync(u.RequireId(), r, ct))
            .Validate<OwnExerciseRequest>().WithSummary("Adds an exercise for this person only.");
        exercises.MapGet("/{id:guid}", (Guid id, ExerciseService s, ICurrentUser u, CancellationToken ct) => s.GetDetailAsync(u.RequireId(), id, ct)).Viewable();
        exercises.MapPut("/{id:guid}", (Guid id, UpdateExerciseRequest r, ExerciseService s, ICurrentUser u, CancellationToken ct) =>
            s.UpdateAsync(u.RequireId(), id, r, ct)).Validate<UpdateExerciseRequest>();
        exercises.MapPost("/{id:guid}/snooze", async (Guid id, SnoozeRequest r, ExerciseService s, ICurrentUser u, CancellationToken ct) =>
        {
            await s.SnoozeAsync(u.RequireId(), id, r.Days, ct);
            return Results.NoContent();
        });
        exercises.MapDelete("/{id:guid}", async (Guid id, ExerciseService s, ICurrentUser u, CancellationToken ct) =>
        {
            await s.RemoveAsync(u.RequireId(), id, ct);
            return Results.NoContent();
        });
        exercises.MapGet("/{id:guid}/picture", async (Guid id, ExerciseService s, ICurrentUser u, HttpResponse response, CancellationToken ct) =>
        {
            var file = await s.GetPictureAsync(u.RequireId(), id, ct);
            // The app asks for it with its version in the address, so a copy never gets old.
            response.Headers.CacheControl = "private, max-age=31536000, immutable";
            return Results.Bytes(file, "application/octet-stream");
        }).Viewable();
        exercises.MapPut("/{id:guid}/picture", (Guid id, HttpRequest r, ExerciseService s, ICurrentUser u, CancellationToken ct) =>
            s.KeepPictureAsync(u.RequireId(), id, r.Body, ct)).Accepts<byte[]>("application/octet-stream");
        exercises.MapDelete("/{id:guid}/picture", (Guid id, ExerciseService s, ICurrentUser u, CancellationToken ct) => s.DropPictureAsync(u.RequireId(), id, ct));
        exercises.MapPost("/{id:guid}/merge", (Guid id, MergeExerciseRequest r, ExerciseService s, ICurrentUser u, CancellationToken ct) =>
            s.MergeAsync(u.RequireId(), id, r.IntoId, ct));
    }

    /// <summary>Spelled as in the answers: "monday".</summary>
    private static DayOfWeek? Weekday(string name) => Enum.TryParse<DayOfWeek>(name, ignoreCase: true, out var day) && Enum.IsDefined(day) ? day : null;
}
