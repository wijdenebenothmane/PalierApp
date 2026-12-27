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

        api.MapGet("/board", (ProgressService s, ICurrentUser u, CancellationToken ct) => s.GetBoardAsync(u.RequireId(), ct))
            .WithTags("Progress").WithSummary("What to lift next, most urgent first.");
        api.MapGet("/stats", (ProgressService s, ICurrentUser u, CancellationToken ct, int weeks = 12) => s.GetStatsAsync(u.RequireId(), weeks, ct))
            .WithTags("Progress");

        var workouts = api.MapGroup("/workouts").WithTags("Workouts");
        workouts.MapGet("/", (DateOnly from, DateOnly to, WorkoutService s, ICurrentUser u, CancellationToken ct) => s.ListAsync(u.RequireId(), from, to, ct));
        workouts.MapGet("/{date}", async (DateOnly date, WorkoutService s, ICurrentUser u, CancellationToken ct) =>
            await s.GetAsync(u.RequireId(), date, ct) is { } w ? Results.Ok(w) : Results.NotFound()).Produces<WorkoutDto>();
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

        var exercises = api.MapGroup("/exercises").WithTags("Exercises");
        exercises.MapGet("/", (ExerciseService s, ICurrentUser u, CancellationToken ct, string? search = null) => s.ListAsync(u.RequireId(), search, ct));
        exercises.MapPost("/", (CreateExerciseRequest r, ExerciseService s, ICurrentUser u, CancellationToken ct) => s.CreateAsync(u.RequireId(), r, ct))
            .Validate<CreateExerciseRequest>();
        exercises.MapGet("/{id:guid}", (Guid id, ExerciseService s, ICurrentUser u, CancellationToken ct) => s.GetDetailAsync(u.RequireId(), id, ct));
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
        });
        exercises.MapPut("/{id:guid}/picture", (Guid id, HttpRequest r, ExerciseService s, ICurrentUser u, CancellationToken ct) =>
            s.KeepPictureAsync(u.RequireId(), id, r.Body, ct)).Accepts<byte[]>("application/octet-stream");
        exercises.MapDelete("/{id:guid}/picture", (Guid id, ExerciseService s, ICurrentUser u, CancellationToken ct) => s.DropPictureAsync(u.RequireId(), id, ct));
        exercises.MapPost("/{id:guid}/merge", (Guid id, MergeExerciseRequest r, ExerciseService s, ICurrentUser u, CancellationToken ct) =>
            s.MergeAsync(u.RequireId(), id, r.IntoId, ct));
    }
}
