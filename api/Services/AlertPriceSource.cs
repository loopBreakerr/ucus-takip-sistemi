using UcusTakip.Data;
using UcusTakip.Data.Entities;

namespace UcusTakip.Api.Services;

/// <summary>Alarm ayarları (Alerts:*).</summary>
/// <param name="Interval">Arka plan kontrol aralığı.</param>
/// <param name="CacheOnly">Alerts:Provider=SerpApi: fiyat yalnızca arama önbelleğinden okunur.</param>
/// <param name="CacheDuration">Önbellek kaydının geçerlilik süresi (Flights:CacheHours).</param>
public record AlertOptions(TimeSpan Interval, bool CacheOnly, TimeSpan CacheDuration);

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
        if (overrides.TryGet(flight.FlightNumber, flight.FlightDate, out var forced))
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
