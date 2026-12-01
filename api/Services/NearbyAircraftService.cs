using System.Globalization;
using Microsoft.Extensions.Caching.Memory;
using UcusTakip.Api.Models;

namespace UcusTakip.Api.Services;

/// <summary>
/// Yakındaki uçaklar için 10 saniyelik bellek önbelleği: harita her yenilendiğinde dış API'ye gidilmez.
/// Anahtar yuvarlanmış (lat, lon, dist) üçlüsüdür; hatalı cevaplar önbelleğe alınmaz.
/// </summary>
public class NearbyAircraftService(AdsbLolClient client, IMemoryCache cache)
{
    public static readonly TimeSpan CacheDuration = TimeSpan.FromSeconds(10);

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

        cache.Set(key, result, CacheDuration);
        return result;
    }
}
