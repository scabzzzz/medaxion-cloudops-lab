using HealthPortal.Data;
using Microsoft.Extensions.Diagnostics.HealthChecks;

namespace HealthPortal.Infrastructure;

/// <summary>
/// READINESS check only (mapped to /health/ready). Never wire this into the
/// ALB / container liveness check: if the DB has a blip, every task would be
/// marked unhealthy and replaced at once - turning a DB incident into a full
/// outage. Liveness asks "is this process OK?", readiness asks "can it do
/// useful work right now?".
/// </summary>
public sealed class DatabaseHealthCheck(Database db) : IHealthCheck
{
    public async Task<HealthCheckResult> CheckHealthAsync(HealthCheckContext context, CancellationToken ct = default)
    {
        if (!db.IsConfigured)
            return HealthCheckResult.Healthy("Database not configured (optional dependency)");

        try
        {
            await using var conn = await db.OpenAsync(ct);
            await using var cmd = conn.CreateCommand();
            cmd.CommandText = "SELECT 1";
            await cmd.ExecuteScalarAsync(ct);
            return HealthCheckResult.Healthy("Database reachable");
        }
        catch (Exception ex)
        {
            return HealthCheckResult.Unhealthy("Database unreachable", ex);
        }
    }
}
