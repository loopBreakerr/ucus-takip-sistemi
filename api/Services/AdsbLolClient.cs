using System.Globalization;
using System.Net;
using System.Text.Json;
using UcusTakip.Api.Models;

namespace UcusTakip.Api.Services;

/// <summary>ADSB.lol'a ulaşılamadığında ya da cevap geçersiz olduğunda fırlatılır; mesaj kullanıcıya gösterilebilir.</summary>
public class AdsbLolException(string message, Exception? inner = null) : Exception(message, inner);

/// <summary>ADSB.lol 429 verdi: anahtarsız kullanımda IP başına günlük istek sınırı vardır.</summary>
public class AdsbLolRateLimitException(TimeSpan? retryAfter)
    : AdsbLolException("Uçak verisi günlük istek sınırına ulaştı, daha sonra tekrar deneyin.")
{
    /// <summary>ADSB.lol'un Retry-After başlığı; yoksa null.</summary>
    public TimeSpan? RetryAfter { get; } = retryAfter;
}

/// <summary>ADSB.lol (açık ADS-B verisi) istemcisi. Adres Adsb:BaseUrl ayarından gelir.</summary>
public class AdsbLolClient(HttpClient httpClient, ILogger<AdsbLolClient> logger)
{
    private const string UnavailableMessage = "Uçak verisi servisine şu an ulaşılamıyor.";

    /// <summary>Verilen noktanın dist deniz mili çevresindeki uçaklar. Konumu olmayanlar elenir.</summary>
    public async Task<IReadOnlyList<NearbyAircraft>> GetNearbyAsync(
        double lat, double lon, int distNm, CancellationToken cancellationToken = default)
    {
        var url = string.Create(CultureInfo.InvariantCulture, $"v2/point/{lat:0.######}/{lon:0.######}/{distNm}");
        return await GetAircraftAsync(url, cancellationToken);
    }

    /// <summary>
    /// Verilen çağrı koduyla yayın yapan uçaklar (docs/samples/adsblol_callsign.json).
    /// Böyle bir uçak yoksa ADSB.lol 200 ve boş liste döner. Konumu olmayanlar elenir.
    /// </summary>
    public Task<IReadOnlyList<NearbyAircraft>> GetByCallsignAsync(
        string callsign, CancellationToken cancellationToken = default) =>
        GetAircraftAsync($"v2/callsign/{Uri.EscapeDataString(callsign)}", cancellationToken);

    private async Task<IReadOnlyList<NearbyAircraft>> GetAircraftAsync(string url, CancellationToken cancellationToken)
    {
        AdsbLolResponse? payload;
        try
        {
            using var response = await httpClient.GetAsync(url, cancellationToken);
            if (response.StatusCode == HttpStatusCode.TooManyRequests)
            {
                var retryAfter = response.Headers.RetryAfter?.Delta;
                logger.LogWarning("ADSB.lol istek sınırı doldu (429). Retry-After: {RetryAfter}", retryAfter);
                throw new AdsbLolRateLimitException(retryAfter);
            }

            if (!response.IsSuccessStatusCode)
            {
                logger.LogWarning("ADSB.lol HTTP hatası döndürdü: {StatusCode}", (int)response.StatusCode);
                throw new AdsbLolException(UnavailableMessage);
            }

            payload = await response.Content.ReadFromJsonAsync<AdsbLolResponse>(cancellationToken);
        }
        catch (AdsbLolException)
        {
            throw;
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
            throw; // İstemci isteği iptal etti: hata değil.
        }
        catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or JsonException or NotSupportedException)
        {
            logger.LogWarning("ADSB.lol isteği başarısız oldu ({ExceptionType}).", ex.GetType().Name);
            throw new AdsbLolException(UnavailableMessage, ex);
        }

        if (payload is null)
        {
            logger.LogWarning("ADSB.lol boş cevap döndürdü.");
            throw new AdsbLolException(UnavailableMessage);
        }

        return (payload.Aircraft ?? [])
            .Select(ToNearby)
            .OfType<NearbyAircraft>()
            .ToList();
    }

    /// <summary>Konumu ya da kimliği olmayan uçak için null döner.</summary>
    private static NearbyAircraft? ToNearby(AdsbLolAircraft a)
    {
        if (a is not { Lat: { } lat, Lon: { } lon } || !double.IsFinite(lat) || !double.IsFinite(lon))
            return null;
        if (string.IsNullOrWhiteSpace(a.Hex))
            return null;

        var (altitude, onGround) = ParseAltitude(a.AltBaro, a.AltGeom);

        return new NearbyAircraft(
            Hex: a.Hex.Trim().ToLowerInvariant(),
            Callsign: NullIfBlank(a.Flight),
            Registration: NullIfBlank(a.Registration),
            Type: NullIfBlank(a.Type),
            Latitude: lat,
            Longitude: lon,
            AltitudeFeet: altitude,
            GroundSpeedKnots: Finite(a.GroundSpeed),
            HeadingDegrees: Finite(a.Track) ?? Finite(a.CalcTrack),
            OnGround: onGround);
    }

    // alt_baro: sayı ya da "ground". Yerdeyse irtifa 0; alt_baro yoksa alt_geom denenir.
    private static (int? Altitude, bool OnGround) ParseAltitude(JsonElement? baro, JsonElement? geom)
    {
        if (baro is { ValueKind: JsonValueKind.String } text
            && string.Equals(text.GetString()?.Trim(), "ground", StringComparison.OrdinalIgnoreCase))
            return (0, true);

        return (ToFeet(baro) ?? ToFeet(geom), false);
    }

    private static int? ToFeet(JsonElement? value) =>
        value is { ValueKind: JsonValueKind.Number } n && n.TryGetDouble(out var d) && double.IsFinite(d)
            ? (int)Math.Round(d)
            : null;

    private static string? NullIfBlank(string? value) =>
        string.IsNullOrWhiteSpace(value) ? null : value.Trim();

    private static double? Finite(double? value) =>
        value is { } v && double.IsFinite(v) ? v : null;
}
