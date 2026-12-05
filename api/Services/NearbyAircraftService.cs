using System.Globalization;
using Microsoft.Extensions.Caching.Memory;
using UcusTakip.Api.Models;

namespace UcusTakip.Api.Services;

/// <summary>
/// Uçak sorguları için kısa süreli bellek önbelleği (nearby 30 sn, çağrı kodu 10 sn): günlük istek kotası korunur.
/// Anahtar yuvarlanmış (lat, lon, dist) üçlüsü ya da çağrı kodudur; hatalı cevaplar önbelleğe alınmaz.
/// </summary>
public class NearbyAircraftService(AdsbLolClient client, IMemoryCache cache)
{
    public static readonly TimeSpan NearbyCacheDuration = TimeSpan.FromSeconds(30);
    public static readonly TimeSpan CallsignCacheDuration = TimeSpan.FromSeconds(10);

    /// <summary>Koordinatlar 2 ondalığa (yaklaşık 1 km) yuvarlanır; hem önbellek anahtarı hem dış istek bunu kullanır.</summary>
    public const int CoordinateDecimals = 2;

    public async Task<NearbyAircraftResponse> GetNearbyAsync(
        double lat, double lon, int distNm, CancellationToken cancellationToken = default)
    {
        var roundedLat = Math.Round(lat, CoordinateDecimals);
        var roundedLon = Math.Round(lon, CoordinateDecimals);
        var key = string.Create(CultureInfo.InvariantCulture, $"nearby:{roundedLat:0.00}:{roundedLon:0.00}:{distNm}");

        if (cache.TryGetValue(key, out NearbyAircraftResponse? cached) && cached is not null)
            return cached;

        var aircraft = await client.GetNearbyAsync(roundedLat, roundedLon, distNm, cancellationToken);
        var result = new NearbyAircraftResponse(aircraft.Count, DateTimeOffset.UtcNow, aircraft);

        cache.Set(key, result, NearbyCacheDuration);
        return result;
    }

    /// <summary>
    /// Çağrı koduyla uçak; görünmüyorsa null. Birden fazla eşleşmede havadaki tercih edilir.
    /// "Görünmüyor" cevabı da (ADSB.lol'un başarılı boş cevabı) 10 saniye saklanır.
    /// </summary>
    /// <param name="callsign">Büyük harfe çevrilmiş, doğrulanmış çağrı kodu.</param>
    public async Task<NearbyAircraft?> FindByCallsignAsync(string callsign, CancellationToken cancellationToken = default)
    {
        var key = $"callsign:{callsign}";

        if (cache.TryGetValue(key, out IReadOnlyList<NearbyAircraft>? matches) && matches is not null)
            return matches.FirstOrDefault();

        matches = (await client.GetByCallsignAsync(callsign, cancellationToken))
            .OrderBy(a => a.OnGround)
            .ToList();

        cache.Set(key, matches, CallsignCacheDuration);
        return matches.FirstOrDefault();
    }
}
