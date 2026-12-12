using UcusTakip.Data.Entities;
using UcusTakip.Data.Pricing;

namespace UcusTakip.Data.Alerts;

/// <summary>Alarm ayarları (Alerts:*).</summary>
/// <param name="Interval">Arka plan kontrol aralığı.</param>
/// <param name="CacheOnly">Alerts:Provider=SerpApi: fiyat yalnızca arama önbelleğinden okunur.</param>
/// <param name="CacheDuration">Önbellek kaydının geçerlilik süresi (Flights:CacheHours).</param>
public record AlertOptions(TimeSpan Interval, bool CacheOnly, TimeSpan CacheDuration)
{
    /// <summary>Ayar değerlerinden üretir. Aralık en az 1 dakika, en çok 30 gündür; varsayılan 24 saat.</summary>
    public static AlertOptions From(string? provider, double? intervalHours, double? cacheHours)
    {
        var interval = intervalHours is > 0 ? intervalHours.Value : 24;
        return new AlertOptions(
            TimeSpan.FromHours(Math.Clamp(interval, 1.0 / 60, 720)),
            string.Equals(provider, "SerpApi", StringComparison.OrdinalIgnoreCase),
            TimeSpan.FromHours(Math.Max(0, cacheHours ?? 24)));
    }
}

/// <summary>Bir seferin güncel fiyatı (USD). Source: "override", "simulated" ya da "cache".</summary>
public record AlertPrice(decimal Price, string Source, bool IsSimulated);

/// <summary>
/// Alarm kontrolünün fiyat kaynağı. Hiçbir durumda dış servise istek atmaz (SerpApi kotası harcanmaz):
/// önce geçici sahte fiyat, sonra ayara göre simüle sağlayıcı ya da arama önbelleği.
/// </summary>
public class AlertPriceSource(
    AlertOptions options,
    PriceOverrideStore overrides,
    SimulatedPriceProvider simulated,
    AppDbContext db)
{
    /// <summary>Fiyat bulunamıyorsa (önbellek modunda kayıt yoksa) null; o alarm atlanır.</summary>
    public async Task<AlertPrice?> GetAsync(Flight flight, CancellationToken cancellation)
    {
        if (await overrides.FindAsync(flight.FlightNumber, flight.FlightDate, cancellation) is { } forced)
            return new AlertPrice(forced, "override", IsSimulated: true);

        if (!options.CacheOnly)
        {
            var price = await simulated.PriceForAsync(flight.Origin, flight.Destination, flight.FlightDate, flight.FlightNumber);
            return new AlertPrice(price, "simulated", IsSimulated: true);
        }

        var cache = new SearchCacheService(db, TimeProvider.System, options.CacheDuration);
        var offers = await cache.TryGetAsync(flight.Origin, flight.Destination, flight.FlightDate, cancellation);
        var wanted = PriceOverrideStore.Normalize(flight.FlightNumber);
        var offer = offers?.FirstOrDefault(o => o.Currency == "USD" && PriceOverrideStore.Normalize(o.FlightNumber) == wanted);
        return offer is null ? null : new AlertPrice(offer.Price, "cache", offer.IsSimulated);
    }
}
