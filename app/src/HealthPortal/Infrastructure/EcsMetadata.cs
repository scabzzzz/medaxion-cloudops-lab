using System.Text.Json;

namespace HealthPortal.Infrastructure;

public sealed record EcsTaskInfo(string? Cluster, string? TaskArn, string? Family, string? Revision,
    string? AvailabilityZone, string? LaunchType);

/// <summary>
/// Reads the ECS Task Metadata Endpoint v4. ECS injects
/// ECS_CONTAINER_METADATA_URI_V4 into every container; it's a link-local
/// HTTP endpoint that only this task can reach. Locally it's unset, so we
/// return null and the Platform page says "not running on ECS".
/// </summary>
public sealed class EcsMetadata(HttpClient http, IConfiguration config, ILogger<EcsMetadata> log)
{
    public async Task<EcsTaskInfo?> GetTaskAsync(CancellationToken ct)
    {
        var baseUri = config["ECS_CONTAINER_METADATA_URI_V4"];
        if (string.IsNullOrEmpty(baseUri)) return null;

        try
        {
            using var doc = JsonDocument.Parse(await http.GetStringAsync($"{baseUri}/task", ct));
            var root = doc.RootElement;
            string? Get(string name) => root.TryGetProperty(name, out var v) ? v.ToString() : null;
            return new EcsTaskInfo(Get("Cluster"), Get("TaskARN"), Get("Family"), Get("Revision"),
                Get("AvailabilityZone"), Get("LaunchType"));
        }
        catch (Exception ex)
        {
            log.LogWarning(ex, "Could not read ECS task metadata");
            return null;
        }
    }
}
