namespace HealthPortal.Infrastructure;

/// <summary>
/// All runtime configuration, read once from environment variables.
/// 12-factor style: the same image runs locally, in CI and in ECS; only the
/// environment differs. Every dependency is optional so the site still
/// renders when the DB or bucket isn't wired up (e.g. in tests).
/// </summary>
public sealed record AppSettings
{
    public string? DbHost { get; init; }
    public int DbPort { get; init; } = 3306;
    public string DbName { get; init; } = "healthportal";
    public string? DbUser { get; init; }
    public string? DbPassword { get; init; }
    /// <summary>RDS enforces require_secure_transport=1, so TLS is the default.</summary>
    public string DbSslMode { get; init; } = "Required";

    public string? DocsBucket { get; init; }
    public string? DataProtectionSsmPrefix { get; init; }
    public string AppEnv { get; init; } = "local";
    public string AppVersion { get; init; } = "dev";

    public bool DatabaseConfigured =>
        !string.IsNullOrWhiteSpace(DbHost) && !string.IsNullOrWhiteSpace(DbUser);

    public bool DocumentsConfigured => !string.IsNullOrWhiteSpace(DocsBucket);

    public static AppSettings FromConfiguration(IConfiguration c) => new()
    {
        DbHost = c["DB_HOST"],
        DbPort = int.TryParse(c["DB_PORT"], out var port) ? port : 3306,
        DbName = c["DB_NAME"] ?? "healthportal",
        DbUser = c["DB_USER"],
        DbPassword = c["DB_PASSWORD"],
        DbSslMode = c["DB_SSL_MODE"] ?? "Required",
        DocsBucket = c["DOCS_BUCKET"],
        DataProtectionSsmPrefix = c["DATAPROTECTION_SSM_PREFIX"],
        AppEnv = c["APP_ENV"] ?? "local",
        AppVersion = c["APP_VERSION"] ?? "dev",
    };
}
