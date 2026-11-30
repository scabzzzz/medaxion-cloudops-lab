using HealthPortal.Infrastructure;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.RazorPages;

namespace HealthPortal.Pages;

// Enforce the size limit at the framework level too, so an oversized request
// is rejected before it's buffered, not just after.
[RequestFormLimits(MultipartBodyLengthLimit = MaxBytes + 64 * 1024)]
[RequestSizeLimit(MaxBytes + 64 * 1024)]
public class DocumentsModel(DocumentStore store, ILogger<DocumentsModel> log) : PageModel
{
    public const long MaxBytes = 5 * 1024 * 1024;

    public bool Configured => store.IsConfigured;
    public string? BucketName => store.BucketName;
    public IReadOnlyList<StoredDocument> Documents { get; private set; } = [];

    [TempData] public string? Message { get; set; }
    [TempData] public string? ErrorMessage { get; set; }

    [BindProperty] public IFormFile? Upload { get; set; }

    public async Task OnGetAsync(CancellationToken ct)
    {
        if (!store.IsConfigured) return;
        try
        {
            Documents = await store.ListAsync(ct);
        }
        catch (Exception ex)
        {
            log.LogError(ex, "Failed to list documents");
            ErrorMessage = "Could not list documents from S3. Check the task role permissions.";
        }
    }

    // Razor Pages validates the antiforgery token on POST automatically.
    public async Task<IActionResult> OnPostAsync(CancellationToken ct)
    {
        if (!store.IsConfigured) return RedirectToPage();

        if (Upload is null || Upload.Length == 0)
            ErrorMessage = "Choose a file to upload.";
        else if (Upload.Length > MaxBytes)
            ErrorMessage = "Files must be 5 MB or smaller.";
        else
        {
            try
            {
                await store.UploadAsync(Upload, ct);
                Message = $"Uploaded {Upload.FileName}.";
            }
            catch (Exception ex)
            {
                log.LogError(ex, "Upload failed");
                ErrorMessage = "Upload failed. Check the task role permissions.";
            }
        }
        // Post/Redirect/Get: refreshing the page won't re-submit the upload.
        return RedirectToPage();
    }
}
