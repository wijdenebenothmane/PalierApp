using System.Threading.RateLimiting;
using FluentValidation;
using Microsoft.AspNetCore.Diagnostics;
using Microsoft.AspNetCore.Mvc;
using Microsoft.OpenApi;
using Palier.Application.Exceptions;
using Palier.Application.Services;
using static Palier.Application.Localization.Lang;
using ValidationException = Palier.Application.Exceptions.ValidationException;

namespace Palier.Api.Extensions;

public static class HostExtensions
{
    public const string AuthPolicy = "auth";

    public static IServiceCollection AddAppCors(this IServiceCollection services, IConfiguration configuration, IHostEnvironment environment)
    {
        var origins = (configuration.GetSection("Cors:AllowedOrigins").Get<string[]>() ?? [])
            .Where(o => !string.IsNullOrWhiteSpace(o)).Select(o => o.TrimEnd('/')).ToHashSet(StringComparer.OrdinalIgnoreCase);

        return services.AddCors(o => o.AddDefaultPolicy(p => p
            // `flutter run -d chrome` picks a random port, so any localhost origin is fine in development.
            .SetIsOriginAllowed(origin => origins.Contains(origin) ||
                environment.IsDevelopment() && Uri.TryCreate(origin, UriKind.Absolute, out var uri) && uri.IsLoopback)
            .AllowAnyHeader().AllowAnyMethod()));
    }

    public static IServiceCollection AddAuthRateLimiting(this IServiceCollection services) => services.AddRateLimiter(o =>
    {
        o.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
        o.AddPolicy(AuthPolicy, context => RateLimitPartition.GetFixedWindowLimiter(
            context.Connection.RemoteIpAddress?.ToString() ?? "unknown",
            _ => new FixedWindowRateLimiterOptions { PermitLimit = 30, Window = TimeSpan.FromMinutes(1) }));
    });

    public static IServiceCollection AddSwaggerDocs(this IServiceCollection services) => services
        .AddEndpointsApiExplorer()
        .AddSwaggerGen(o =>
        {
            o.SwaggerDoc("v1", new OpenApiInfo { Title = "Palier API", Version = "v1", Description = "Workout log with progressive overload." });
            o.AddSecurityDefinition("Bearer", new OpenApiSecurityScheme { Type = SecuritySchemeType.Http, Scheme = "bearer", BearerFormat = "JWT" });
            o.AddSecurityRequirement(document => new OpenApiSecurityRequirement { [new OpenApiSecuritySchemeReference("Bearer", document)] = [] });
        });

    /// <summary>Runs the FluentValidation validator of the body before the endpoint.</summary>
    public static RouteHandlerBuilder Validate<TBody>(this RouteHandlerBuilder builder) where TBody : class =>
        builder.AddEndpointFilter(async (context, next) =>
        {
            if (context.Arguments.OfType<TBody>().FirstOrDefault() is not { } body)
                return Results.Problem(statusCode: 400, title: T("Missing request body.", "Corps de requête manquant."));
            var result = await context.HttpContext.RequestServices.GetRequiredService<IValidator<TBody>>()
                .ValidateAsync(body, context.HttpContext.RequestAborted);
            return result.IsValid ? await next(context) : Results.ValidationProblem(result.ToDictionary());
        }).ProducesValidationProblem();
}

public sealed class AppExceptionHandler(IProblemDetailsService problems, ILogger<AppExceptionHandler> logger) : IExceptionHandler
{
    public async ValueTask<bool> TryHandleAsync(HttpContext context, Exception exception, CancellationToken ct)
    {
        ProblemDetails problem = exception switch
        {
            ValidationException v => new HttpValidationProblemDetails(v.Errors) { Status = 400, Title = T("Please check your input.", "Vérifiez votre saisie.") },
            NotFoundException => new() { Status = 404, Title = T("Not found", "Introuvable"), Detail = exception.Message },
            ConflictException => new() { Status = 409, Title = T("Conflict", "Conflit"), Detail = exception.Message },
            ForbiddenException => new() { Status = 403, Title = T("Not allowed", "Non autorisé"), Detail = exception.Message },
            UnauthorizedException => new() { Status = 401, Title = T("Not signed in", "Non connecté"), Detail = exception.Message },
            BadHttpRequestException bad => new() { Status = bad.StatusCode, Title = T("Invalid request", "Requête invalide") },
            _ => new() { Status = 500, Title = T("Something went wrong on the server.", "Une erreur est survenue sur le serveur.") }
        };
        if (problem.Status >= 500) logger.LogError(exception, "Unhandled error on {Method} {Path}", context.Request.Method, context.Request.Path);

        context.Response.StatusCode = problem.Status!.Value;
        return await problems.TryWriteAsync(new() { HttpContext = context, ProblemDetails = problem, Exception = exception });
    }
}

/// <summary>
/// Checks for reminders while the server is awake. On a host that sleeps, a scheduled call to
/// POST /api/jobs/reminders does the same work (see .github/workflows/reminders.yml).
/// </summary>
public sealed class ReminderWorker(IServiceScopeFactory scopes, ILogger<ReminderWorker> logger) : BackgroundService
{
    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        using var timer = new PeriodicTimer(TimeSpan.FromMinutes(30));
        while (await timer.WaitForNextTickAsync(stoppingToken))
        {
            try
            {
                await using var scope = scopes.CreateAsyncScope();
                await scope.ServiceProvider.GetRequiredService<ReminderService>().RunAsync(stoppingToken);
            }
            catch (Exception e) when (e is not OperationCanceledException)
            {
                logger.LogError(e, "Reminder run failed");
            }
        }
    }
}
