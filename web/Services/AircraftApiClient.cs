using System.Net;

namespace UcusTakip.Web.Services;

/// <summary>API'nin cevabı olduğu gibi (durum kodu + gövde).</summary>
public record AircraftProxyResult(int StatusCode, string Body);

/// <summary>Sunucu tarafından api/aircraft/* uçlarını çağırır; tarayıcı API'ye doğrudan gitmez (CORS gerekmez).</summary>
public class AircraftApiClient(HttpClient http, ILogger<AircraftApiClient> logger)
{
    public const string UnavailableMessage = "Uçak verisine şu an ulaşılamıyor.";

    public static AircraftProxyResult Unavailable { get; } =
        new((int)HttpStatusCode.BadGateway, $"{{\"error\":\"{UnavailableMessage}\"}}");

    /// <summary>
    /// lat/lon/dist olduğu gibi iletilir; doğrulamayı API yapar. 200, 400 ve 429 cevapları aynen döner,
    /// API'nin 502'si 502 olarak döner; ulaşılamama ve beklenmeyen durumlar 502 + genel mesajdır.
    /// </summary>
    public Task<AircraftProxyResult> NearbyAsync(
        string? lat, string? lon, string? dist, CancellationToken cancellationToken = default)
    {
        var url = $"api/aircraft/nearby?lat={Uri.EscapeDataString(lat ?? "")}" +
                  $"&lon={Uri.EscapeDataString(lon ?? "")}&dist={Uri.EscapeDataString(dist ?? "")}";
        return ForwardAsync(url, allowNotFound: false, cancellationToken);
    }

    /// <summary>api/aircraft/callsign/{callsign}. 200, 400, 404, 429 ve 502 aynen döner.</summary>
    public Task<AircraftProxyResult> ByCallsignAsync(string? callsign, CancellationToken cancellationToken = default)
    {
        // Boş, "." ve ".." yol parçası olarak başka bir API adresine dönüşürdü; API'ye gönderilmez.
        var code = callsign?.Trim() ?? "";
        if (code is "" or "." or "..")
            return Task.FromResult(new AircraftProxyResult((int)HttpStatusCode.BadRequest,
                "{\"error\":\"Çağrı kodu 2-8 harf ya da rakam olmalıdır (örn. THY1).\"}"));

        return ForwardAsync($"api/aircraft/callsign/{Uri.EscapeDataString(code)}", allowNotFound: true, cancellationToken);
    }

    /// <summary>api/aircraft/by-flight. 200, 400, 404, 429 ve 502 aynen döner.</summary>
    public Task<AircraftProxyResult> ByFlightAsync(string? flightNumber, CancellationToken cancellationToken = default) =>
        ForwardAsync($"api/aircraft/by-flight?flightNumber={Uri.EscapeDataString(flightNumber ?? "")}",
            allowNotFound: true, cancellationToken);

    private async Task<AircraftProxyResult> ForwardAsync(
        string url, bool allowNotFound, CancellationToken cancellationToken)
    {
        try
        {
            using var response = await http.GetAsync(url, cancellationToken);
            var body = await response.Content.ReadAsStringAsync(cancellationToken);

            if (response.StatusCode is HttpStatusCode.OK or HttpStatusCode.BadRequest
                    or HttpStatusCode.TooManyRequests or HttpStatusCode.BadGateway
                || (allowNotFound && response.StatusCode == HttpStatusCode.NotFound))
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
