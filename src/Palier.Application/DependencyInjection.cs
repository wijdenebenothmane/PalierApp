using FluentValidation;
using Microsoft.Extensions.DependencyInjection;
using Palier.Application.Services;

namespace Palier.Application;

public static class DependencyInjection
{
    public static IServiceCollection AddApplication(this IServiceCollection services)
    {
        services.AddValidatorsFromAssembly(typeof(DependencyInjection).Assembly);
        services.AddSingleton(TimeProvider.System);
        services.AddScoped<AccountService>();
        services.AddScoped<FigureService>();
        services.AddScoped<LinkService>();
        services.AddScoped<TrainingContextLoader>();
        services.AddScoped<ExerciseService>();
        services.AddScoped<WorkoutService>();
        services.AddScoped<CardioService>();
        services.AddScoped<ProgressService>();
        services.AddScoped<ReminderService>();
        services.AddScoped<PlanService>();
        services.AddScoped<ExportService>();
        return services;
    }
}
