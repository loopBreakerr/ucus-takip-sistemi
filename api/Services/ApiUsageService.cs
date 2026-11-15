using System.Globalization;
using Microsoft.EntityFrameworkCore;
using UcusTakip.Data;

namespace UcusTakip.Api.Services;

public interface IApiUsageService
{
    /// <summary>İçinde bulunulan ayın ("yyyy-MM") SerpApi istek sayısı. Satır yoksa 0 (yazmaz).</summary>
    Task<int> GetCurrentMonthCountAsync(CancellationToken cancellationToken = default);

    /// <summary>İçinde bulunulan ayın sayacını atomik olarak 1 artırır; satır yoksa oluşturur.</summary>
    Task IncrementAsync(CancellationToken cancellationToken = default);
}

/// <summary>ApiUsage tablosu üzerinden aylık istek sayacı.</summary>
public class ApiUsageService(AppDbContext db, TimeProvider timeProvider) : IApiUsageService
{
    private string CurrentMonth =>
        timeProvider.GetUtcNow().ToString("yyyy-MM", CultureInfo.InvariantCulture);

    public async Task<int> GetCurrentMonthCountAsync(CancellationToken cancellationToken = default)
    {
        var month = CurrentMonth;
        return await db.ApiUsages.AsNoTracking()
            .Where(u => u.Month == month)
            .Select(u => u.RequestCount)
            .FirstOrDefaultAsync(cancellationToken);
    }

    public async Task IncrementAsync(CancellationToken cancellationToken = default)
    {
        var month = CurrentMonth;

        // Tek SQL ifadesi: satır yoksa 1 ile oluşturur, varsa sayacı veritabanında artırır.
        // Month üzerindeki unique indeks sayesinde eşzamanlı isteklerde artış kaybolmaz.
        await db.Database.ExecuteSqlInterpolatedAsync($"""
            INSERT INTO "ApiUsage" ("Month", "RequestCount")
            VALUES ({month}, 1)
            ON CONFLICT ("Month")
            DO UPDATE SET "RequestCount" = "ApiUsage"."RequestCount" + 1
            """, cancellationToken);
    }
}
