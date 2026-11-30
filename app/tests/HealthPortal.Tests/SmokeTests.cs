using System.Net;
using Microsoft.AspNetCore.Mvc.Testing;
using Xunit;

namespace HealthPortal.Tests;

/// <summary>
/// In-memory integration tests: WebApplicationFactory boots the real app
/// (real routing, DI, Razor) on a test server - no ports, no Docker, no AWS.
/// With no DB_HOST / DOCS_BUCKET set, these also prove the app degrades
/// gracefully when optional dependencies are absent.
/// </summary>
public class SmokeTests(WebApplicationFactory<Program> factory) : IClassFixture<WebApplicationFactory<Program>>
{
    private readonly HttpClient _client = factory.CreateClient();
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    [Fact]
    public async Task Health_returns_200()
    {
        var response = await _client.GetAsync("/health", Ct);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("Healthy", await response.Content.ReadAsStringAsync(Ct));
    }

    [Fact]
    public async Task Readiness_is_healthy_when_database_is_not_configured()
    {
        var response = await _client.GetAsync("/health/ready", Ct);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task Home_page_renders_brand()
    {
        var response = await _client.GetAsync("/", Ct);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Contains("CareBridge Health", await response.Content.ReadAsStringAsync(Ct));
    }

    [Theory]
    [InlineData("/Providers")]
    [InlineData("/Documents")]
    [InlineData("/Platform")]
    public async Task Pages_render_without_optional_dependencies(string path)
    {
        var response = await _client.GetAsync(path, Ct);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }
}
