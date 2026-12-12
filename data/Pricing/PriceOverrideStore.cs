using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;

namespace UcusTakip.Data.Pricing;

public record PriceOverrideItem(string FlightNumber, DateOnly Date, decimal Price);

/// <summary>
/// Demo için geçici sahte fiyatlar (sefer numarası + tarih). api ve web ayrı süreçler olduğu için
/// veritabanında tutulur.
/// </summary>
public class PriceOverrideStore(AppDbContext db, ILogger<PriceOverrideStore> logger)
{
    public const int MaxFlightNumberLength = 10;
    public const decimal MaxPrice = 1_000_000m;

    /// <summary>"TK 1865", "tk1865" aynı seferdir.</summary>
    public static string Normalize(string flightNumber) =>
        string.Concat(flightNumber.Where(c => !char.IsWhiteSpace(c))).ToUpperInvariant();

    public static bool IsValidFlightNumber(string? value) =>
        !string.IsNullOrWhiteSpace(value) && value.Trim().Length <= MaxFlightNumberLength;

    /// <summary>Kuruşa yuvarlandıktan sonra sıfırdan büyük ve üst sınırın altında olmalı.</summary>
    public static bool IsValidPrice(decimal price) => price <= MaxPrice && Round(price) > 0;

    /// <summary>Tanımlar; aynı sefer ve tarih için varsa günceller.</summary>
    public async Task SetAsync(string flightNumber, DateOnly date, decimal price, CancellationToken cancellation = default)
    {
        var number = Normalize(flightNumber);
        var amount = Round(price);
        var now = DateTime.UtcNow;

        await db.Database.ExecuteSqlInterpolatedAsync($"""
            INSERT INTO "PriceOverrides" ("FlightNumber", "TravelDate", "Price", "CreatedAt")
            VALUES ({number}, {date}, {amount}, {now})
            ON CONFLICT ("FlightNumber", "TravelDate")
            DO UPDATE SET "Price" = EXCLUDED."Price", "CreatedAt" = EXCLUDED."CreatedAt"
            """, cancellation);
    }

    public async Task<bool> RemoveAsync(string flightNumber, DateOnly date, CancellationToken cancellation = default)
    {
        var number = Normalize(flightNumber);
        return await db.PriceOverrides
            .Where(o => o.FlightNumber == number && o.TravelDate == date)
            .ExecuteDeleteAsync(cancellation) > 0;
    }

    public async Task<decimal?> FindAsync(string flightNumber, DateOnly date, CancellationToken cancellation = default)
    {
        var number = Normalize(flightNumber);
        return await db.PriceOverrides.AsNoTracking()
            .Where(o => o.FlightNumber == number && o.TravelDate == date)
            .Select(o => (decimal?)o.Price)
            .FirstOrDefaultAsync(cancellation);
    }

    public async Task<IReadOnlyList<PriceOverrideItem>> ListAsync(CancellationToken cancellation = default) =>
        await db.PriceOverrides.AsNoTracking()
            .OrderBy(o => o.TravelDate).ThenBy(o => o.FlightNumber)
            .Select(o => new PriceOverrideItem(o.FlightNumber, o.TravelDate, o.Price))
            .ToListAsync(cancellation);

    /// <summary>
    /// Arama sonuçlarına yansıtmak için o günün sahte fiyatları. Veritabanı yoksa arama bozulmaz: boş döner.
    /// </summary>
    public async Task<IReadOnlyDictionary<string, decimal>> GetForSearchAsync(DateOnly date)
    {
        try
        {
            using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(3));
            return await db.PriceOverrides.AsNoTracking()
                .Where(o => o.TravelDate == date)
                .ToDictionaryAsync(o => o.FlightNumber, o => o.Price, timeout.Token);
        }
        catch (Exception ex)
        {
            logger.LogWarning(ex, "Sahte fiyatlar okunamadı; arama onlarsız yapılıyor.");
            return new Dictionary<string, decimal>();
        }
    }

    private static decimal Round(decimal price) => Math.Round(price, 2, MidpointRounding.AwayFromZero);
}
