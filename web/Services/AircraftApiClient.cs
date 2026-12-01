using System.Net;

namespace UcusTakip.Web.Services;

/// <summary>API'nin cevabı olduğu gibi (durum kodu + gövde).</summary>
public record AircraftProxyResult(int StatusCode, string Body);

/// <summary>Sunucu tarafından api/aircraft/nearby çağırır; tarayıcı API'ye doğrudan gitmez (CORS gerekmez).</summary>
public class AircraftApiClient(HttpClient http, ILogger<AircraftApiClient> logger)
{
    public const string UnavailableMessage = "Uçak verisine şu an ulaşılamıyor.";

    public static AircraftProxyResult Unavailable { get; } =
        new((int)HttpStatusCode.BadGateway, $"{{\"error\":\"{UnavailableMessage}\"}}");

    /// <summary>
    /// lat/lon/dist olduğu gibi iletilir; doğrulamayı API yapar. 200 ve 400 cevapları aynen döner,
    /// API'nin 502'si 502 olarak döner; ulaşılamama ve beklenmeyen durumlar 502 + genel mesajdır.
    /// </summary>
    public async Task<AircraftProxyResult> NearbyAsync(
        string? lat, string? lon, string? dist, CancellationToken cancellationToken = default)
    {
        var url = $"api/aircraft/nearby?lat={Uri.EscapeDataString(lat ?? "")}" +
                  $"&lon={Uri.EscapeDataString(lon ?? "")}&dist={Uri.EscapeDataString(dist ?? "")}";

        try
        {
            using var response = await http.GetAsync(url, cancellationToken);
            var body = await response.Content.ReadAsStringAsync(cancellationToken);

            if (response.StatusCode is HttpStatusCode.OK or HttpStatusCode.BadRequest or HttpStatusCode.BadGateway)
                return new AircraftProxyResult((int)response.StatusCode, body);

            logger.LogWarning("Uçak API'si beklenmeyen durum kodu döndürdü: {StatusCode}", (int)response.StatusCode);
            return Unavailable;
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException)
        {
            if (cancellationToken.IsCancellationRequested)
                throw;

            logger.LogWarning("Uçak API'sine ulaşılamadı ({ExceptionType}).", ex.GetType().Name);
            return Unavailable;
        }
    }
}
