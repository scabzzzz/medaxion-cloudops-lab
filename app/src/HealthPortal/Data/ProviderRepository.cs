namespace HealthPortal.Data;

public sealed record Provider(string Name, string Specialty, string Facility, bool AcceptingPatients);

public sealed record DbInfo(string Version, string? TlsCipher);

public sealed class ProviderRepository(Database db)
{
    public async Task<IReadOnlyList<Provider>> ListAsync(CancellationToken ct)
    {
        await using var conn = await db.OpenAsync(ct);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = """
            SELECT name, specialty, facility, accepting_patients
            FROM providers ORDER BY name
            """;
        await using var reader = await cmd.ExecuteReaderAsync(ct);

        var results = new List<Provider>();
        while (await reader.ReadAsync(ct))
        {
            results.Add(new Provider(
                reader.GetString(0), reader.GetString(1), reader.GetString(2), reader.GetBoolean(3)));
        }
        return results;
    }

    /// <summary>
    /// Server version plus the negotiated TLS cipher - proof on the Platform
    /// page that traffic to the DB really is encrypted.
    /// </summary>
    public async Task<DbInfo> GetInfoAsync(CancellationToken ct)
    {
        await using var conn = await db.OpenAsync(ct);
        await using var cmd = conn.CreateCommand();
        cmd.CommandText = "SELECT VERSION(), (SELECT VARIABLE_VALUE FROM performance_schema.session_status WHERE VARIABLE_NAME = 'Ssl_cipher')";
        await using var reader = await cmd.ExecuteReaderAsync(ct);
        await reader.ReadAsync(ct);
        var cipher = reader.IsDBNull(1) ? null : reader.GetString(1);
        return new DbInfo(reader.GetString(0), string.IsNullOrEmpty(cipher) ? null : cipher);
    }
}
