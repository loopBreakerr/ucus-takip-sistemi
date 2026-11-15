using UcusTakip.Api.Models;

namespace UcusTakip.Api.Services;

/// <summary>
/// Gerçek sağlayıcıyı (SerpApi) aylık kota sayacıyla sarar; kota dolunca, sayaç okunamayınca
/// ya da gerçek sağlayıcı hata verince simüle sağlayıcıya düşer.
/// İstek başına (scoped) kullanılır: <see cref="Source"/> o isteğin gerçekte kullanılan kaynağıdır.
/// </summary>
public class FallbackPriceProvider(
    IFlightPriceProvider primary,
    IFlightPriceProvider fallback,
    IApiUsageService usage,
    int monthlyLimit,
    ILogger<FallbackPriceProvider> logger) : IFlightPriceProvider
{
    private static readonly TimeSpan CounterReadTimeout = TimeSpan.FromSeconds(5);

    private string? _source;

    /// <summary>SearchAsync çağrısından sonra gerçekte kullanılan sağlayıcının adı.</summary>
    public string Source => _source ?? fallback.Source;

    public async Task<IReadOnlyList<FlightOffer>> SearchAsync(string from, string to, DateOnly date)
    {
        // 1) Kota kontrolü. Sayaç okunamıyorsa kotayı yakmamak için gerçek isteği atmayız.
        int used;
        try
        {
            using var cts = new CancellationTokenSource(CounterReadTimeout);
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

        // 2) Gerçek sağlayıcı. Hata ya da zaman aşımında sayaç artmaz (başarısız arama ücretlendirilmez).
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

        // 3) Başarılı istekten sonra sayacı artır. Artırma başarısız olsa bile sonuç döner.
        try
        {
            await usage.IncrementAsync();
        }
        catch (Exception ex)
        {
            logger.LogWarning("Aylık kota sayacı artırılamadı ({ExceptionType}).", ex.GetType().Name);
        }

        return offers;
    }

    private async Task<IReadOnlyList<FlightOffer>> UseFallbackAsync(string from, string to, DateOnly date)
    {
        _source = fallback.Source;
        return await fallback.SearchAsync(from, to, date);
    }
}
