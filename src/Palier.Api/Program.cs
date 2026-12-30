using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.EntityFrameworkCore;
using Palier.Api.Endpoints;
using Palier.Api.Extensions;
using Palier.Api.Mcp;
using Palier.Application;
using Palier.Infrastructure;
using Palier.Infrastructure.Persistence;

var builder = WebApplication.CreateBuilder(args);
builder.Configuration.AddJsonFile("appsettings.Local.json", optional: true);

builder.Services
    .AddApplication()
    .AddInfrastructure(builder.Configuration)
    .AddPalierAuth(builder.Configuration)
    .AddAppCors(builder.Configuration, builder.Environment)
    .AddAuthRateLimiting()
    .AddPalierMcp()
    .AddSwaggerDocs();

builder.Services.ConfigureHttpJsonOptions(o =>
{
    o.SerializerOptions.Converters.Add(new JsonStringEnumConverter(JsonNamingPolicy.CamelCase));
    o.SerializerOptions.DefaultIgnoreCondition = JsonIgnoreCondition.WhenWritingNull;
});
builder.Services.AddProblemDetails();
builder.Services.AddExceptionHandler<AppExceptionHandler>();
builder.Services.AddHealthChecks();
builder.Services.AddHostedService<ReminderWorker>();

builder.Services.Configure<ForwardedHeadersOptions>(o =>
{
    // The container only ever sits behind the host's proxy.
    o.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
    o.KnownIPNetworks.Clear();
    o.KnownProxies.Clear();
});

var app = builder.Build();

app.UseForwardedHeaders();
app.UseRequestLocalization(o => o.SetDefaultCulture("en").AddSupportedCultures("en", "fr").AddSupportedUICultures("en", "fr"));
app.UseExceptionHandler();
app.UseStatusCodePages();
app.UseSwagger();
app.UseSwaggerUI(o => o.SwaggerEndpoint("/swagger/v1/swagger.json", "Palier API v1"));

// Online the site is on Vercel. On a computer, tools/start.mjs gives its folder and one process serves everything.
var servesApp = File.Exists(Path.Combine(app.Environment.WebRootPath ?? "wwwroot", "index.html"));
// The site ships files ASP.NET has no type for (the figures of the 3D guide), and that folder holds nothing but the site.
// "no-cache" means "ask first": after a deployment nobody is left on the old version.
var appFiles = new StaticFileOptions
{
    ServeUnknownFileTypes = true,
    DefaultContentType = "application/octet-stream",
    OnPrepareResponse = file => file.Context.Response.Headers.CacheControl = "no-cache",
};
if (servesApp) app.UseDefaultFiles().UseStaticFiles(appFiles);

app.UseRouting();
app.UseCors();
app.UseRateLimiter();
app.UseAuthentication();
app.UseAuthorization();
app.UseProfileView();

app.MapHealthChecks("/health");
app.MapAccountEndpoints();
app.MapLinkEndpoints();
app.MapTrainingEndpoints();
app.MapCardioEndpoints();
app.MapPushEndpoints();
app.MapMcp(PalierAuth.McpRoute).RequireAuthorization();
if (servesApp) app.MapFallbackToFile("{*path:nonfile:regex(^(?!api/|assets/|mcp|swagger|health).*$)}", "index.html", appFiles);
else if (app.Configuration["Site:Url"] is { Length: > 0 } site)
{
    // Old bookmarks and reminders still lead here.
    IResult ToSite(HttpRequest r) => Results.Redirect($"{site.TrimEnd('/')}{r.Path}{r.QueryString}");
    app.MapGet("/", ToSite).ExcludeFromDescription();
    app.MapFallback("{*path:nonfile:regex(^(?!api/|assets/|mcp|swagger|health).*$)}", ToSite).ExcludeFromDescription();
}
else app.MapGet("/", () => Results.Redirect("/swagger")).ExcludeFromDescription();

if (app.Configuration.GetValue("Database:MigrateOnStartup", app.Environment.IsDevelopment()))
{
    await using var scope = app.Services.CreateAsyncScope();
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    await db.Database.MigrateAsync();
    await CatalogSeeder.SyncAsync(db);
}

await app.RunAsync();
