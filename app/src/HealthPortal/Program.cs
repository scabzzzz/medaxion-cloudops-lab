using Amazon.S3;
using HealthPortal.Data;
using HealthPortal.Infrastructure;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.AspNetCore.Diagnostics.HealthChecks;
using Microsoft.AspNetCore.HttpOverrides;

var builder = WebApplication.CreateBuilder(args);

var settings = AppSettings.FromConfiguration(builder.Configuration);
builder.Services.AddSingleton(settings);

builder.Services.AddRazorPages();

// --- Data tier (optional) -------------------------------------------------
builder.Services.AddSingleton<Database>();
builder.Services.AddSingleton<ProviderRepository>();
builder.Services.AddHostedService<DatabaseInitializer>();

// --- S3 --------------------------------------------------------------------
// Region comes from AWS_REGION, credentials from the ECS task role.
builder.Services.AddSingleton<IAmazonS3>(_ => new AmazonS3Client());
builder.Services.AddSingleton<DocumentStore>();

// --- ECS task metadata (Platform page) -------------------------------------
builder.Services.AddHttpClient<EcsMetadata>(c => c.Timeout = TimeSpan.FromSeconds(2));

// --- Health checks: liveness vs readiness ---------------------------------
builder.Services.AddHealthChecks()
    .AddCheck<DatabaseHealthCheck>("database", tags: ["ready"]);

// --- Data Protection -------------------------------------------------------
// Antiforgery tokens and auth cookies are encrypted with Data Protection keys.
// By default each container generates its own keys in memory, so with 2+ tasks
// behind an ALB (no sticky sessions) a form rendered by task A fails
// validation on task B ("antiforgery token could not be decrypted").
// Fix: a shared key ring - here SSM Parameter Store, scoped by IAM to a prefix.
if (!string.IsNullOrWhiteSpace(settings.DataProtectionSsmPrefix))
{
    builder.Services.AddDataProtection()
        .SetApplicationName("HealthPortal")
        .PersistKeysToAWSSystemsManager(settings.DataProtectionSsmPrefix);
}

// --- Forwarded headers ------------------------------------------------------
// Request path: browser -> CloudFront -> ALB -> container. Without this the
// app sees the ALB's private IP as the client and "http" as the scheme.
// The ALB's IP isn't known ahead of time, so we clear the trusted-proxy lists.
// That's safe here ONLY because the task's security group accepts traffic
// from the ALB alone - nothing else can reach the container to spoof headers.
builder.Services.Configure<ForwardedHeadersOptions>(o =>
{
    o.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
    o.KnownIPNetworks.Clear();
    o.KnownProxies.Clear();
    o.ForwardLimit = null; // walk the whole chain: client, CloudFront edge, ...
});

var app = builder.Build();

app.UseForwardedHeaders();

if (!app.Environment.IsDevelopment())
{
    app.UseExceptionHandler("/Error");
    // No UseHttpsRedirection/HSTS in the app: TLS terminates at CloudFront.
    // The app only ever speaks HTTP on 8080 inside the VPC.
}

app.UseStaticFiles();
app.UseRouting();
app.UseAuthorization();

// Liveness: no checks at all, just "the process is serving HTTP".
// Used by the ALB target group and the container health check.
app.MapHealthChecks("/health", new HealthCheckOptions { Predicate = _ => false });

// Readiness: checks dependencies (DB). For humans, dashboards and alarms.
app.MapHealthChecks("/health/ready", new HealthCheckOptions
{
    Predicate = check => check.Tags.Contains("ready"),
});

app.MapRazorPages();

app.Run();

// Exposes the compiler-generated Program class to WebApplicationFactory<Program> in tests.
public partial class Program;
