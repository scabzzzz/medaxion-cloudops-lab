using HealthPortal.Infrastructure;
using MySqlConnector;

namespace HealthPortal.Data;

/// <summary>
/// Thin wrapper around a pooled MySqlDataSource. Plain ADO.NET (no EF) keeps
/// the SQL visible, which is the point of a learning repo.
/// </summary>
public sealed class Database : IAsyncDisposable
{
    private readonly MySqlDataSource? _dataSource;

    public Database(AppSettings settings)
    {
        if (!settings.DatabaseConfigured) return;

        var csb = new MySqlConnectionStringBuilder
        {
            Server = settings.DbHost,
            Port = (uint)settings.DbPort,
            Database = settings.DbName,
            UserID = settings.DbUser,
            Password = settings.DbPassword,
            // "Required" = encrypt, but don't validate the CA chain. Production
            // hardening: VerifyCA + bundle the RDS CA cert into the image.
            SslMode = Enum.Parse<MySqlSslMode>(settings.DbSslMode, ignoreCase: true),
            ConnectionTimeout = 5,
        };
        _dataSource = new MySqlDataSource(csb.ConnectionString);
    }

    public bool IsConfigured => _dataSource is not null;

    public ValueTask<MySqlConnection> OpenAsync(CancellationToken ct) =>
        _dataSource is null
            ? throw new InvalidOperationException("Database is not configured.")
            : _dataSource.OpenConnectionAsync(ct);

    public ValueTask DisposeAsync() => _dataSource?.DisposeAsync() ?? ValueTask.CompletedTask;
}
