using HealthPortal.Data;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace HealthPortal.Pages;

public class ProvidersModel(Database db, ProviderRepository repo, ILogger<ProvidersModel> log) : PageModel
{
    public bool Configured => db.IsConfigured;
    public IReadOnlyList<Provider> Providers { get; private set; } = [];
    public string? Error { get; private set; }

    public async Task OnGetAsync(CancellationToken ct)
    {
        if (!db.IsConfigured) return;
        try
        {
            Providers = await repo.ListAsync(ct);
        }
        catch (Exception ex)
        {
            // Degrade gracefully: the page renders with a message instead of a 500.
            log.LogError(ex, "Failed to load providers");
            Error = DatabaseInitializer.Initialized
                ? "The provider directory is temporarily unavailable."
                : "The database is still initializing. Try again in a few seconds.";
        }
    }
}
