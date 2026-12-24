using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.AspNetCore.StaticFiles;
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

// When the web app has been built into wwwroot, one process serves everything.
var servesApp = File.Exists(Path.Combine(app.Environment.WebRootPath ?? "wwwroot", "index.html"));
// Flutter ships files ASP.NET has no type for (.frag shaders), and that folder holds nothing but the app.
// "no-cache" means "ask first": after a deployment nobody is left on the old version.
// The shaders of the 3D guide are text for the most part: under that name, Render's network sends them compressed, 0.6 MB instead of 3.4.
var fileTypes = new FileExtensionContentTypeProvider();
fileTypes.Mappings[".shaderbundle"] = "text/plain";
var appFiles = new StaticFileOptions
{
    ContentTypeProvider = fileTypes,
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

app.MapHealthChecks("/health");
app.MapAccountEndpoints();
app.MapTrainingEndpoints();
app.MapPushEndpoints();
app.MapMcp(PalierAuth.McpRoute).RequireAuthorization();
if (servesApp) app.MapFallbackToFile("{*path:nonfile:regex(^(?!api/|assets/|mcp|swagger|health).*$)}", "index.html", appFiles);
else app.MapGet("/", () => Results.Redirect("/swagger")).ExcludeFromDescription();

if (app.Configuration.GetValue("Database:MigrateOnStartup", app.Environment.IsDevelopment()))
{
    await using var scope = app.Services.CreateAsyncScope();
    var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
    await db.Database.MigrateAsync();
    await CatalogSeeder.SyncAsync(db);
}

await app.RunAsync();
