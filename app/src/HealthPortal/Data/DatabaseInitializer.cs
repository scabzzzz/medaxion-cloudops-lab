namespace HealthPortal.Data;

/// <summary>
/// Creates the schema and seed data in the background, retrying until the DB
/// is reachable. Why background + retry instead of failing at startup?
///  - The app must pass its /health check (and serve pages) even while the
///    DB is still booting or briefly unavailable.
///  - Several tasks start at once in ECS; the DDL is idempotent
///    (IF NOT EXISTS / INSERT IGNORE + a unique key) so they can race safely.
/// Real systems would use a migration tool run once by the pipeline.
/// </summary>
public sealed class DatabaseInitializer(Database db, ILogger<DatabaseInitializer> log) : BackgroundService
{
    private static readonly TimeSpan RetryDelay = TimeSpan.FromSeconds(10);

    public static bool Initialized { get; private set; }

    private const string Schema = """
        CREATE TABLE IF NOT EXISTS providers (
            id                 INT AUTO_INCREMENT PRIMARY KEY,
            name               VARCHAR(100) NOT NULL,
            specialty          VARCHAR(100) NOT NULL,
            facility           VARCHAR(100) NOT NULL,
            accepting_patients BOOLEAN      NOT NULL DEFAULT TRUE,
            UNIQUE KEY uq_providers_name (name)
        );
        """;

    private const string Seed = """
        INSERT IGNORE INTO providers (name, specialty, facility, accepting_patients) VALUES
            ('Dr. Amara Okafor',   'Anesthesiology',   'CareBridge Riverside', TRUE),
            ('Dr. Liam Chen',      'Cardiology',       'CareBridge Riverside', TRUE),
            ('Dr. Sofia Marquez',  'Family Medicine',  'CareBridge Northgate', FALSE),
            ('Dr. Noah Patel',     'Orthopedics',      'CareBridge Northgate', TRUE),
            ('Dr. Grace Kim',      'Pediatrics',       'CareBridge Lakeside',  TRUE),
            ('Dr. Ethan Brooks',   'Pain Management',  'CareBridge Lakeside',  FALSE);
        """;

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        if (!db.IsConfigured)
        {
            log.LogInformation("Database not configured; skipping schema initialization");
            return;
        }

        while (!stoppingToken.IsCancellationRequested)
        {
            try
            {
                await using var conn = await db.OpenAsync(stoppingToken);
                await using var cmd = conn.CreateCommand();
                cmd.CommandText = Schema + Seed;
                await cmd.ExecuteNonQueryAsync(stoppingToken);
                Initialized = true;
                log.LogInformation("Database schema ready");
                return;
            }
            catch (Exception ex) when (!stoppingToken.IsCancellationRequested)
            {
                log.LogWarning("Database not ready ({Message}); retrying in {Delay}s",
                    ex.Message, RetryDelay.TotalSeconds);
                await Task.Delay(RetryDelay, stoppingToken);
            }
        }
    }
}
