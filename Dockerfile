# One image serves everything: API, MCP and web app. Build context: the root of the repo.
FROM debian:stable-slim AS web
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils && rm -rf /var/lib/apt/lists/*
RUN git clone --depth 1 --branch 3.50.3 https://github.com/flutter/flutter.git /flutter
# Flutter's archives name an owner that some build machines (Render) do not have: as root, tar would fail trying to set it.
ENV PATH="/flutter/bin:$PATH" TAR_OPTIONS=--no-same-owner
RUN git config --global --add safe.directory /flutter && flutter precache --web
WORKDIR /app
COPY app/pubspec.yaml app/pubspec.lock ./
RUN flutter pub get
# The first build compiles the shaders of the 3D engine, which takes minutes. In a layer of its own this happens only when the
# packages change. If it fails here, the real build below simply does it.
COPY app/web ./web
RUN cp pubspec.yaml /tmp/pubspec.yaml && sed -i '/^flutter:$/,$d' pubspec.yaml && mkdir lib \
 && echo "import 'package:flutter_scene/scene.dart'; void main() => Scene.initializeStaticResources();" > lib/main.dart \
 && (flutter build web --release --no-wasm-dry-run --no-web-resources-cdn || true) \
 && rm -rf lib build && cp /tmp/pubspec.yaml pubspec.yaml
COPY app/ ./
RUN flutter build web --release --no-wasm-dry-run --no-web-resources-cdn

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
COPY --from=web /app/build/web ./wwwroot
ENV ASPNETCORE_ENVIRONMENT=Production Database__MigrateOnStartup=true
EXPOSE 8080
USER $APP_UID
CMD ["sh", "-c", "ASPNETCORE_URLS=http://+:${PORT:-8080} exec dotnet Palier.Api.dll"]
