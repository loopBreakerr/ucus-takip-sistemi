using System.Globalization;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using UcusTakip.Data.Entities;
using UcusTakip.Data.Services;

namespace UcusTakip.Data.Alerts;

/// <summary>Bir kontrol turunun sayıları.</summary>
/// <param name="Checked">Fiyatına bakılan alarm.</param>
/// <param name="Triggered">Bu turda bildirim üretilen alarm.</param>
/// <param name="Rearmed">Fiyat hedefin üstüne çıktığı için yeniden kurulan alarm.</param>
/// <param name="Skipped">Fiyat bulunamadığı için atlanan alarm.</param>
/// <param name="Deactivated">Kalkışı geçtiği için pasif yapılan alarm.</param>
/// <param name="Failed">Hata alan alarm (loglanır, tur devam eder).</param>
public record AlertCheckResult(int Checked, int Triggered, int Rearmed, int Skipped, int Deactivated, int Failed);

/// <summary>
/// Aktif alarmların güncel fiyatına bakar. Fiyat hedefe inince bir kez bildirim üretir;
/// fiyat hedefin üstüne çıkınca alarm yeniden kurulur.
/// </summary>
public class AlertCheckService(AppDbContext db, AlertPriceSource prices, ILogger<AlertCheckService> logger)
{
    // PostgreSQL danışma kilidinin anahtarı (uygulamaya özgü sabit bir sayı).
    private const long LockKey = 7_461_001;

    public async Task<AlertCheckResult> RunAsync(CancellationToken cancellation)
    {
        // api (arka plan görevi, yönetici ucu) ve web (yönetici sayfası) ayrı süreçlerdir. Aynı anda çalışıp
        // çift bildirim üretmesinler diye kilit veritabanında, aynı bağlantı açık tutularak alınır.
        await db.Database.OpenConnectionAsync(cancellation);
        try
        {
            await db.Database.ExecuteSqlAsync($"SELECT pg_advisory_lock({LockKey})", cancellation);
            try
            {
                return await CheckAsync(cancellation);
            }
            finally
            {
                await db.Database.ExecuteSqlAsync($"SELECT pg_advisory_unlock({LockKey})", CancellationToken.None);
            }
        }
        finally
        {
            await db.Database.CloseConnectionAsync();
        }
    }

    private async Task<AlertCheckResult> CheckAsync(CancellationToken cancellation)
    {
        var alerts = await db.PriceAlerts
            .Include(a => a.UserFlight!).ThenInclude(f => f.Flight)
            .Where(a => a.IsActive && a.FlightId != null)
            .ToListAsync(cancellation);

        int checkedCount = 0, triggered = 0, rearmed = 0, skipped = 0, deactivated = 0, failed = 0;
        // Aynı seferi bekleyen alarmlar için fiyat bir kez alınır, geçmişe bir satır yazılır.
        var priceByFlight = new Dictionary<int, AlertPrice?>();

        foreach (var alert in alerts)
        {
            try
            {
                var userFlight = alert.UserFlight!;
                if (PriceAlertService.HasDeparted(userFlight.DepartureTime))
                {
                    alert.IsActive = false;
                    await db.SaveChangesAsync(cancellation);
                    deactivated++;
                    continue;
                }

                var flight = userFlight.Flight;
                if (!priceByFlight.TryGetValue(flight.Id, out var current))
                {
                    current = await prices.GetAsync(flight, cancellation);
                    if (current is not null)
                    {
                        db.PriceHistories.Add(new PriceHistory
                        {
                            FlightNumber = flight.FlightNumber,
                            Origin = flight.Origin,
                            Destination = flight.Destination,
                            TravelDate = flight.FlightDate,
                            Price = current.Price,
                            Currency = PriceAlertService.Currency,
                            IsSimulated = current.IsSimulated,
                            Source = current.Source,
                            CheckedAt = DateTime.UtcNow
                        });
                        await db.SaveChangesAsync(cancellation);
                    }
                    priceByFlight[flight.Id] = current;
                }

                if (current is null)
                {
                    skipped++;
                    continue;
                }
                checkedCount++;

                var reached = current.Price <= alert.TargetPrice;
                if (reached && alert.TriggeredAt is null)
                {
                    // Bildirim ile "tetiklendi" işareti aynı kayıtta yazılır.
                    db.Notifications.Add(new Notification
                    {
                        UserId = alert.UserId,
                        AlertId = alert.Id,
                        Message = Message(userFlight.FlightNumber, current.Price, alert.TargetPrice),
                        CreatedAt = DateTime.UtcNow
                    });
                    alert.TriggeredAt = DateTime.UtcNow;
                    await db.SaveChangesAsync(cancellation);
                    triggered++;
                }
                else if (!reached && alert.TriggeredAt is not null)
                {
                    alert.TriggeredAt = null;
                    await db.SaveChangesAsync(cancellation);
                    rearmed++;
                }
            }
            catch (Exception ex) when (!cancellation.IsCancellationRequested)
            {
                // Ör. alarm kontrol sırasında silindi: bu alarmın değişikliklerini bırak, diğerlerine devam et.
                logger.LogWarning(ex, "Alarm {AlertId} kontrol edilemedi.", alert.Id);
                foreach (var entry in db.ChangeTracker.Entries().Where(e => e.State != EntityState.Unchanged).ToList())
                    entry.State = EntityState.Detached;
                failed++;
            }
        }

        return new AlertCheckResult(checkedCount, triggered, rearmed, skipped, deactivated, failed);
    }

    // "TK 1865 fiyatı hedefinize indi: 215 USD (hedef 220 USD)"
    private static string Message(string flightNumber, decimal price, decimal target) => string.Create(
        CultureInfo.InvariantCulture,
        $"{flightNumber} fiyatı hedefinize indi: {price:0.##} {PriceAlertService.Currency} (hedef {target:0.##} {PriceAlertService.Currency})");
}
