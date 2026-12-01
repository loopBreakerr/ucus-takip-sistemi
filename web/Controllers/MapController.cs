using Microsoft.AspNetCore.Mvc;
using UcusTakip.Web.Services;

namespace UcusTakip.Web.Controllers;

/// <summary>Canlı uçak haritası. Giriş gerektirmez.</summary>
public class MapController(AircraftApiClient apiClient) : Controller
{
    // GET /Map → harita sayfası
    public IActionResult Index() => View();

    // GET /Map/Aircraft?lat=&lon=&dist= → API'nin api/aircraft/nearby cevabı (sunucu tarafı çağrı, CORS gerekmez).
    // API ulaşılamazsa 502 { "error": "..." }.
    [HttpGet]
    public async Task<IActionResult> Aircraft(string? lat, string? lon, string? dist, CancellationToken cancellationToken)
    {
        var result = await apiClient.NearbyAsync(lat, lon, dist, cancellationToken);

        // Harita sürekli yenilenir; ara belleklerin eski konumları göstermesini engelle.
        Response.Headers.CacheControl = "no-store";
        return new ContentResult
        {
            Content = result.Body,
            ContentType = "application/json; charset=utf-8",
            StatusCode = result.StatusCode
        };
    }
}
