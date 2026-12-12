using Microsoft.EntityFrameworkCore;
using Npgsql;
using UcusTakip.Data.Entities;

namespace UcusTakip.Data.Services;

/// <summary>Kullanıcının bir fiyat alarmı, sefer bilgisiyle. UserFlightId, uçuş listesindeki seferin Id değeridir.</summary>
public record PriceAlertItem(
    int Id,
    int UserFlightId,
    decimal TargetPrice,
    string Currency,
    bool IsActive,
    bool IsTriggered,
    DateTime? TriggeredAt,
    DateTime CreatedAt,
    string FlightNumber,
    string Airline,
    string From,
    string To,
    DateTime DepartureTime);

/// <summary>Bir seferin son alarm kontrolünde görülen fiyatı. CheckedAt UTC'dir.</summary>
public record PriceCheck(decimal Price, string Currency, DateTime CheckedAt);

public enum PriceAlertAddStatus
{
    Added,
    Invalid,
    FlightNotFound,
    Duplicate
}

/// <summary>Added ise Item dolu; diğer durumlarda Error kullanıcıya gösterilebilecek mesajdır.</summary>
public record PriceAlertAddResult(PriceAlertAddStatus Status, PriceAlertItem? Item = null, string? Error = null);

/// <summary>
/// Fiyat alarmları. userId her zaman oturumdan (JWT ya da çerez) alınmalıdır, istek gövdesinden değil.
/// </summary>
public class PriceAlertService(AppDbContext db)
{
    /// <summary>Hedef fiyatlar bu para birimindedir.</summary>
    public const string Currency = "USD";

    private const decimal MaxPrice = 9_999_999_999_999_999.99m;
    private const string DuplicateMessage = "Bu sefer için zaten aktif bir alarmınız var.";

    /// <summary>Kalkış saati havalimanının yerel saatidir; sunucunun yerel saatiyle karşılaştırılır.</summary>
    public static bool HasDeparted(DateTime departureTime) => departureTime <= DateTime.Now;

    /// <summary>Kullanıcının listesindeki sefere hedef fiyat koyar. Bir seferde tek aktif alarm olabilir.</summary>
    public async Task<PriceAlertAddResult> AddAsync(
        int userId, int? userFlightId, decimal? targetPrice, CancellationToken cancellation = default)
    {
        if (userFlightId is not > 0)
            return Invalid("Sefer (userFlightId) zorunludur.");
        if (targetPrice is not { } raw || raw > MaxPrice || Math.Round(raw, 2, MidpointRounding.AwayFromZero) <= 0)
            return Invalid("Hedef fiyat sıfırdan büyük, geçerli bir tutar olmalıdır.");

        var userFlight = await db.UserFlights
            .Include(x => x.Flight)
            .FirstOrDefaultAsync(x => x.UserId == userId && x.FlightId == userFlightId, cancellation);
        if (userFlight is null)
            return new PriceAlertAddResult(PriceAlertAddStatus.FlightNotFound, Error: "Listenizde böyle bir sefer yok.");
        if (HasDeparted(userFlight.DepartureTime))
            return Invalid("Kalkışı geçmiş bir sefere alarm kurulamaz.");

        var exists = await db.PriceAlerts.AnyAsync(
            a => a.UserId == userId && a.FlightId == userFlightId && a.IsActive, cancellation);
        if (exists)
            return Duplicate();

        var alert = new PriceAlert
        {
            UserId = userId,
            FlightId = userFlight.FlightId,
            Origin = userFlight.Flight.Origin,
            Destination = userFlight.Flight.Destination,
            TravelDate = userFlight.DepartureDate,
            TargetPrice = Math.Round(raw, 2, MidpointRounding.AwayFromZero),
            Currency = Currency,
            IsActive = true,
            CreatedAt = DateTime.UtcNow
        };
        db.PriceAlerts.Add(alert);

        try
        {
            await db.SaveChangesAsync(cancellation);
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            // Aynı anda gelen iki istek: benzersiz indeks ikincisini reddeder.
            db.Entry(alert).State = EntityState.Detached;
            return Duplicate();
        }

        return new PriceAlertAddResult(PriceAlertAddStatus.Added, new PriceAlertItem(
            alert.Id, userFlight.FlightId, alert.TargetPrice, Currency, alert.IsActive, false, null, alert.CreatedAt,
            userFlight.FlightNumber, userFlight.Airline, alert.Origin, alert.Destination, userFlight.DepartureTime));
    }

    /// <summary>Kullanıcının alarmları (pasifler dahil), kalkış zamanına göre.</summary>
    public async Task<IReadOnlyList<PriceAlertItem>> GetForUserAsync(int userId, CancellationToken cancellation = default) =>
        await db.PriceAlerts.AsNoTracking()
            .Where(a => a.UserId == userId && a.UserFlight != null)
            .OrderBy(a => a.UserFlight!.DepartureTime)
            .ThenByDescending(a => a.CreatedAt)
            .Select(a => new PriceAlertItem(
                a.Id, a.UserFlight!.FlightId, a.TargetPrice, a.Currency ?? Currency, a.IsActive,
                a.TriggeredAt != null, a.TriggeredAt, a.CreatedAt,
                a.UserFlight.FlightNumber, a.UserFlight.Airline, a.Origin, a.Destination, a.UserFlight.DepartureTime))
            .ToListAsync(cancellation);

    /// <summary>
    /// Kullanıcının alarm kurduğu seferlerin PriceHistory'deki son fiyatı; anahtar uçuş listesindeki seferin Id'si.
    /// Henüz kontrol edilmemiş sefer sözlükte yer almaz.
    /// </summary>
    public async Task<IReadOnlyDictionary<int, PriceCheck>> GetLastChecksAsync(
        int userId, CancellationToken cancellation = default)
    {
        var rows = await db.PriceAlerts.AsNoTracking()
            .Where(a => a.UserId == userId && a.UserFlight != null)
            .Select(a => new
            {
                FlightId = a.UserFlight!.FlightId,
                Last = db.PriceHistories
                    .Where(h => h.FlightNumber == a.UserFlight!.Flight.FlightNumber
                                && h.Origin == a.Origin && h.Destination == a.Destination
                                && h.TravelDate == a.TravelDate)
                    .OrderByDescending(h => h.CheckedAt)
                    .Select(h => new { h.Price, h.Currency, h.CheckedAt })
                    .FirstOrDefault()
            })
            .ToListAsync(cancellation);

        return rows.Where(r => r.Last is not null)
            .GroupBy(r => r.FlightId)
            .ToDictionary(g => g.Key,
                g => new PriceCheck(g.First().Last!.Price, g.First().Last!.Currency ?? Currency, g.First().Last!.CheckedAt));
    }

    /// <summary>Alarmı yalnızca sahibiyse siler. Kayıt yoksa ya da başkasınınsa false. Bildirimler kalır.</summary>
    public async Task<bool> DeleteAsync(int userId, int id, CancellationToken cancellation = default) =>
        await db.PriceAlerts
            .Where(a => a.UserId == userId && a.Id == id)
            .ExecuteDeleteAsync(cancellation) > 0;

    private static PriceAlertAddResult Invalid(string error) => new(PriceAlertAddStatus.Invalid, Error: error);

    private static PriceAlertAddResult Duplicate() => new(PriceAlertAddStatus.Duplicate, Error: DuplicateMessage);
}
