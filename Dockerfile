# The server: API and MCP. The site is on Vercel (web/), the phone app is built from app/. Build context: the root of the repo.
FROM mcr.microsoft.com/dotnet/sdk:11.0 AS api
WORKDIR /source
COPY Directory.Build.props ./
COPY src/Palier.Domain/Palier.Domain.csproj src/Palier.Domain/
COPY src/Palier.Application/Palier.Application.csproj src/Palier.Application/
COPY src/Palier.Infrastructure/Palier.Infrastructure.csproj src/Palier.Infrastructure/
COPY src/Palier.Api/Palier.Api.csproj src/Palier.Api/
RUN dotnet restore src/Palier.Api/Palier.Api.csproj
COPY src/ src/
RUN dotnet publish src/Palier.Api/Palier.Api.csproj -c Release -o /out --no-restore

FROM mcr.microsoft.com/dotnet/aspnet:11.0
WORKDIR /app
COPY --from=api /out ./
ENV ASPNETCORE_ENVIRONMENT=Production Database__MigrateOnStartup=true
EXPOSE 8080
USER $APP_UID
CMD ["sh", "-c", "ASPNETCORE_URLS=http://+:${PORT:-8080} exec dotnet Palier.Api.dll"]
