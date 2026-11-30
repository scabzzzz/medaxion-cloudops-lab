using Amazon.S3;
using Amazon.S3.Model;

namespace HealthPortal.Infrastructure;

public sealed record StoredDocument(string Key, string FileName, long Size, DateTime? LastModified, string DownloadUrl);

/// <summary>
/// S3-backed upload store. No credentials anywhere in code or config: the AWS
/// SDK's default chain picks up the ECS *task role* automatically, scoped by
/// IAM to just this bucket.
/// </summary>
public sealed class DocumentStore(AppSettings settings)
{
    public const string Prefix = "intake/";
    private static readonly TimeSpan LinkLifetime = TimeSpan.FromMinutes(5);

    // Created ONLY when a bucket is configured. Constructing an AmazonS3Client
    // throws if no region can be resolved - which is exactly the case on a CI
    // runner or a laptop without AWS config. An optional dependency must never
    // be able to break pages that don't use it.
    private readonly IAmazonS3? _s3 = settings.DocumentsConfigured ? new AmazonS3Client() : null;

    private IAmazonS3 S3 => _s3 ?? throw new InvalidOperationException("Document storage is not configured.");

    public bool IsConfigured => settings.DocumentsConfigured;
    public string? BucketName => settings.DocsBucket;

    public async Task UploadAsync(IFormFile file, CancellationToken ct)
    {
        // Never trust client file names as object keys: strip any path and
        // odd characters, and prefix a timestamp so uploads don't collide.
        var safeName = string.Concat(Path.GetFileName(file.FileName)
            .Select(ch => char.IsLetterOrDigit(ch) || ch is '.' or '-' or '_' ? ch : '_'));
        var key = $"{Prefix}{DateTime.UtcNow:yyyyMMdd-HHmmss}-{safeName}";

        await using var stream = file.OpenReadStream();
        await S3.PutObjectAsync(new PutObjectRequest
        {
            BucketName = settings.DocsBucket,
            Key = key,
            InputStream = stream,
            ContentType = string.IsNullOrWhiteSpace(file.ContentType) ? "application/octet-stream" : file.ContentType,
        }, ct);
    }

    public async Task<IReadOnlyList<StoredDocument>> ListAsync(CancellationToken ct)
    {
        var response = await S3.ListObjectsV2Async(new ListObjectsV2Request
        {
            BucketName = settings.DocsBucket,
            Prefix = Prefix,
            MaxKeys = 50,
        }, ct);

        // AWSSDK v4 returns null (not empty) collections when there are no results.
        var docs = new List<StoredDocument>();
        foreach (var obj in (response.S3Objects ?? []).OrderByDescending(o => o.LastModified))
        {
            // Presigned URL: the browser downloads straight from S3 for a few
            // minutes, while the bucket itself stays fully private.
            var url = await S3.GetPreSignedURLAsync(new GetPreSignedUrlRequest
            {
                BucketName = settings.DocsBucket,
                Key = obj.Key,
                Verb = HttpVerb.GET,
                Expires = DateTime.UtcNow.Add(LinkLifetime),
            });
            docs.Add(new StoredDocument(obj.Key, obj.Key[Prefix.Length..], obj.Size ?? 0, obj.LastModified, url));
        }
        return docs;
    }
}
