using HealthPortal.Data;
using HealthPortal.Infrastructure;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace HealthPortal.Pages;

/// <summary>
/// The demo page. Refresh it repeatedly through CloudFront and watch the task
/// ARN / AZ / hostname change: that's the ALB spreading requests across
/// Fargate tasks in two Availability Zones.
/// </summary>
public class PlatformModel(AppSettings settings, EcsMetadata ecs, Database db, ProviderRepository repo) : PageModel
{
    // Headers each hop adds - together they trace the ingress path.
    private static readonly string[] HopHeaders =
    [
        "Host",
        "Via",                     // CloudFront: "1.1 <id>.cloudfront.net (CloudFront)"
        "X-Amz-Cf-Id",             // CloudFront request ID (quote it to AWS support)
        "CloudFront-Viewer-Country",
        "X-Amzn-Trace-Id",         // ALB: request trace ID, also in ALB access logs
        "X-Original-For",          // X-Forwarded-For as received (moved here by UseForwardedHeaders)
        "X-Original-Proto",
        "X-Forwarded-Port",
    ];

    public AppSettings Settings => settings;
    public string Hostname => Environment.MachineName;
    public string? ClientIp => HttpContext.Connection.RemoteIpAddress?.ToString();
    public EcsTaskInfo? Task { get; private set; }
    public string DbStatus { get; private set; } = "not configured";
    public DbInfo? Db { get; private set; }
    public IReadOnlyList<KeyValuePair<string, string>> Hops { get; private set; } = [];

    public async System.Threading.Tasks.Task OnGetAsync(CancellationToken ct)
    {
        Task = await ecs.GetTaskAsync(ct);

        if (db.IsConfigured)
        {
            try
            {
                Db = await repo.GetInfoAsync(ct);
                DbStatus = "connected";
            }
            catch (Exception ex)
            {
                DbStatus = $"unreachable: {ex.Message}";
            }
        }

        Hops = HopHeaders
            .Where(h => Request.Headers.ContainsKey(h))
            .Select(h => KeyValuePair.Create(h, Request.Headers[h].ToString()))
            .ToList();
    }
}
