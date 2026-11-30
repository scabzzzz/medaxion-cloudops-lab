# syntax=docker/dockerfile:1
# Multi-stage build: the SDK (~700 MB) is only used to compile; the final
# image contains just the ASP.NET runtime on Alpine (~120 MB) plus our DLLs.

# ---- build stage -------------------------------------------------------------
FROM mcr.microsoft.com/dotnet/sdk:10.0-alpine AS build
WORKDIR /src

# Copy ONLY the project file first and restore. Docker caches this layer, so
# NuGet packages are re-downloaded only when the .csproj changes - not on
# every code edit.
COPY src/HealthPortal/HealthPortal.csproj src/HealthPortal/
RUN dotnet restore src/HealthPortal/HealthPortal.csproj

COPY src/HealthPortal/ src/HealthPortal/
RUN dotnet publish src/HealthPortal/HealthPortal.csproj \
      --configuration Release --no-restore --output /app/publish

# ---- runtime stage -----------------------------------------------------------
FROM mcr.microsoft.com/dotnet/aspnet:11.0-alpine AS runtime
WORKDIR /app
COPY --from=build /app/publish .

# Listen on 8080: non-root users can't bind ports below 1024.
ENV ASPNETCORE_HTTP_PORTS=8080
EXPOSE 8080

# $APP_UID (1654) is a non-root user built into Microsoft's images. If the app
# is ever compromised, the attacker isn't root inside the container.
USER $APP_UID

ENTRYPOINT ["dotnet", "HealthPortal.dll"]
