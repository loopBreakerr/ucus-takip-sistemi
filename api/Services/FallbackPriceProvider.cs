using UcusTakip.Api.Models;

namespace UcusTakip.Api.Services;

/// <summary>
/// Zincir: önbellek → aylık kota → gerçek sağlayıcı (SerpApi) → simüle yedek.
/// Kota dolunca, sayaç okunamayınca ya da gerçek sağlayıcı hata verince simüle sağlayıcıya düşer;
/// simüle sonuçlar önbelleğe yazılmaz. Önbellek hataları zinciri durdurmaz.
/// İstek başına (scoped) kullanılır: <see cref="Source"/> o isteğin gerçekte kullanılan kaynağıdır.
/// </summary>
public class FallbackPriceProvider(
    IFlightPriceProvider primary,
    IFlightPriceProvider fallback,
    IApiUsageService usage,
    ISearchCacheService cache,
    int monthlyLimit,
    ILogger<FallbackPriceProvider> logger) : IFlightPriceProvider
{
    public const string CacheSource = "cache";

    private static readonly TimeSpan DbReadTimeout = TimeSpan.FromSeconds(5);

    private string? _source;

    /// <summary>SearchAsync çağrısından sonra gerçekte kullanılan kaynağın adı ("cache", "serpapi", "simulated").</summary>
    public string Source => _source ?? fallback.Source;

    public async Task<IReadOnlyList<FlightOffer>> SearchAsync(string from, string to, DateOnly date)
    {
        // 1) Önbellek. Hata olursa (veritabanı yok vb.) atlanır, zincir devam eder.
        try
        {
            using var cts = new CancellationTokenSource(DbReadTimeout);
            var cached = await cache.TryGetAsync(from, to, date, cts.Token);
            if (cached is not null)
            {
                _source = CacheSource;
                return cached;
            }
        }
        catch (Exception ex)
        {
            logger.LogWarning("Önbellek okunamadı ({ExceptionType}); önbellek atlanıyor.", ex.GetType().Name);
        }

        // 2) Kota kontrolü. Sayaç okunamıyorsa kotayı yakmamak için gerçek isteği atmayız.
        int used;
        try
        {
            using var cts = new CancellationTokenSource(DbReadTimeout);
            used = await usage.GetCurrentMonthCountAsync(cts.Token);
        }
        catch (Exception ex)
        {
            logger.LogWarning("Aylık kota sayacı okunamadı ({ExceptionType}); simüle sağlayıcıya düşülüyor.", ex.GetType().Name);
            return await UseFallbackAsync(from, to, date);
        }

        if (used >= monthlyLimit)
        {
            logger.LogWarning("Aylık SerpApi kotası doldu ({Used}/{Limit}); simüle sağlayıcıya düşülüyor.", used, monthlyLimit);
            return await UseFallbackAsync(from, to, date);
        }

        // 3) Gerçek sağlayıcı. Hata ya da zaman aşımında sayaç artmaz (başarısız arama ücretlendirilmez).
        IReadOnlyList<FlightOffer> offers;
        try
        {
            offers = await primary.SearchAsync(from, to, date);
        }
        catch (Exception ex)
        {
            logger.LogWarning("Gerçek uçuş sağlayıcısı başarısız oldu ({ExceptionType}); simüle sağlayıcıya düşülüyor.", ex.GetType().Name);
            return await UseFallbackAsync(from, to, date);
        }

        _source = primary.Source;

        // 4) Başarılı istekten sonra sayacı artır ve sonucu (boş liste dahil) önbelleğe yaz.
        // İkisi de başarısız olsa bile sonuç döner.
        try
        {
            await usage.IncrementAsync();
        }
        catch (Exception ex)
        {
            logger.LogWarning("Aylık kota sayacı artırılamadı ({ExceptionType}).", ex.GetType().Name);
        }

        try
        {
            await cache.SetAsync(from, to, date, offers);
        }
        catch (Exception ex)
        {
            logger.LogWarning("Önbelleğe yazılamadı ({ExceptionType}).", ex.GetType().Name);
        }

        return offers;
    }

    // Simüle sonuçlar bilerek önbelleğe yazılmaz.
    private async Task<IReadOnlyList<FlightOffer>> UseFallbackAsync(string from, string to, DateOnly date)
    {
        _source = fallback.Source;
        return await fallback.SearchAsync(from, to, date);
    }
}
