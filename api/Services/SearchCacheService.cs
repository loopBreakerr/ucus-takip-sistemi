using System.Globalization;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using UcusTakip.Api.Models;
using UcusTakip.Data;

namespace UcusTakip.Api.Services;

public interface ISearchCacheService
{
    /// <summary>Süresi dolmamış kayıt varsa uçuş listesini (boş liste dahil), yoksa null döndürür.</summary>
    Task<IReadOnlyList<FlightOffer>?> TryGetAsync(string from, string to, DateOnly date, CancellationToken cancellationToken = default);

    /// <summary>Sonucu önbelleğe yazar; aynı (from, to, date) kaydı varsa günceller.</summary>
    Task SetAsync(string from, string to, DateOnly date, IReadOnlyList<FlightOffer> offers, CancellationToken cancellationToken = default);
}

/// <summary>SearchCache tablosu üzerinden arama sonucu önbelleği. Giriş kodları büyük harfe normalize edilir.</summary>
public class SearchCacheService(AppDbContext db, TimeProvider timeProvider, TimeSpan cacheDuration) : ISearchCacheService
{
    private static readonly JsonSerializerOptions JsonOptions = new(JsonSerializerDefaults.Web);

    public async Task<IReadOnlyList<FlightOffer>?> TryGetAsync(
        string from, string to, DateOnly date, CancellationToken cancellationToken = default)
    {
        var origin = Normalize(from);
        var destination = Normalize(to);
        var oldestAllowed = timeProvider.GetUtcNow().UtcDateTime - cacheDuration;

        var json = await db.SearchCaches.AsNoTracking()
            .Where(c => c.Origin == origin && c.Destination == destination && c.TravelDate == date
                        && c.FetchedAt >= oldestAllowed)
            .Select(c => c.ResponseJson)
            .FirstOrDefaultAsync(cancellationToken);

        if (json is null) return null;

        try
        {
            return JsonSerializer.Deserialize<List<FlightOffer>>(json, JsonOptions);
        }
        catch (JsonException)
        {
            // Bozuk kayıt önbellek ıskası sayılır; bir sonraki başarılı arama üzerine yazar.
            return null;
        }
    }

    public async Task SetAsync(
        string from, string to, DateOnly date, IReadOnlyList<FlightOffer> offers, CancellationToken cancellationToken = default)
    {
        var origin = Normalize(from);
        var destination = Normalize(to);
        var json = JsonSerializer.Serialize(offers, JsonOptions);
        var fetchedAt = timeProvider.GetUtcNow().UtcDateTime;

        // Tek SQL ifadesi: kayıt yoksa ekler, (Origin, Destination, TravelDate) çakışırsa günceller.
        await db.Database.ExecuteSqlInterpolatedAsync($"""
            INSERT INTO "SearchCache" ("Origin", "Destination", "TravelDate", "ResponseJson", "FetchedAt")
            VALUES ({origin}, {destination}, {date}, CAST({json} AS jsonb), {fetchedAt})
            ON CONFLICT ("Origin", "Destination", "TravelDate")
            DO UPDATE SET "ResponseJson" = EXCLUDED."ResponseJson", "FetchedAt" = EXCLUDED."FetchedAt"
            """, cancellationToken);
    }

    private static string Normalize(string code) => code.Trim().ToUpper(CultureInfo.InvariantCulture);
}
