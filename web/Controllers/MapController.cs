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
    public async Task<IActionResult> Aircraft(string? lat, string? lon, string? dist, CancellationToken cancellationToken) =>
        Forward(await apiClient.NearbyAsync(lat, lon, dist, cancellationToken));

    // GET /Map/Callsign?callsign= → api/aircraft/callsign/{callsign} (durum kodu ve gövde aynen).
    [HttpGet]
    public async Task<IActionResult> Callsign(string? callsign, CancellationToken cancellationToken) =>
        Forward(await apiClient.ByCallsignAsync(callsign, cancellationToken));

    // GET /Map/Flight?flightNumber= → api/aircraft/by-flight (durum kodu ve gövde aynen).
    [HttpGet]
    public async Task<IActionResult> Flight(string? flightNumber, CancellationToken cancellationToken) =>
        Forward(await apiClient.ByFlightAsync(flightNumber, cancellationToken));

    private ContentResult Forward(AircraftProxyResult result)
    {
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
