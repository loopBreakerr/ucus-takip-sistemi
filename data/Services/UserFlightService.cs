using System.Text.RegularExpressions;
using Microsoft.EntityFrameworkCore;
using Npgsql;
using UcusTakip.Data.Entities;

namespace UcusTakip.Data.Services;

/// <summary>
/// Kişisel uçuş listesi; api ve web ortak kullanır. userId her zaman oturumdan
/// (JWT ya da çerez) alınmalıdır, istek gövdesinden değil.
/// </summary>
public partial class UserFlightService(AppDbContext db)
{
    private const int MaxFlightNumberLength = 10;
    private const int MaxAirlineLength = 100;
    private const decimal MaxPrice = 9_999_999_999_999_999.99m;
    private const string DuplicateMessage = "Bu sefer aynı kalkış günü için listenizde zaten var.";

    /// <summary>
    /// Seferi kullanıcının listesine ekler. Aynı sefer numarası aynı kalkış gününe ikinci kez eklenemez.
    /// Geçmiş tarih engellenmez. Varış saati kalkıştan önce olabilir (saatler havalimanı yerel saatidir).
    /// </summary>
    public async Task<UserFlightAddResult> AddAsync(int userId, NewUserFlight input, CancellationToken cancellation = default)
    {
        if (string.IsNullOrWhiteSpace(input.FlightNumber))
            return Invalid("Sefer numarası zorunludur.");
        if (string.IsNullOrWhiteSpace(input.Airline))
            return Invalid("Havayolu zorunludur.");
        if (string.IsNullOrWhiteSpace(input.From))
            return Invalid("Kalkış havalimanı kodu zorunludur.");
        if (string.IsNullOrWhiteSpace(input.To))
            return Invalid("Varış havalimanı kodu zorunludur.");
        if (input.DepartureTime is not { } departureInput || departureInput == default)
            return Invalid("Kalkış zamanı zorunludur.");
        if (input.ArrivalTime is not { } arrivalInput || arrivalInput == default)
            return Invalid("Varış zamanı zorunludur.");

        var flightNumber = NormalizeFlightNumber(input.FlightNumber);
        if (flightNumber.Length > MaxFlightNumberLength || !FlightNumberPattern().IsMatch(flightNumber))
            return Invalid($"Sefer numarası en fazla {MaxFlightNumberLength} karakter olmalı; yalnızca harf ve rakam içerebilir (örn. TK 1865).");

        var airline = input.Airline.Trim();
        if (airline.Length > MaxAirlineLength)
            return Invalid($"Havayolu adı en fazla {MaxAirlineLength} karakter olabilir.");

        var origin = NormalizeCode(input.From);
        if (origin is null)
            return Invalid("Kalkış havalimanı kodu tam 3 harf olmalıdır (örn. IST).");
        var destination = NormalizeCode(input.To);
        if (destination is null)
            return Invalid("Varış havalimanı kodu tam 3 harf olmalıdır (örn. FCO).");
        if (origin == destination)
            return Invalid("Kalkış ve varış havalimanı aynı olamaz.");

        if (input.Price is < 0 or > MaxPrice)
            return Invalid("Fiyat sıfır ya da pozitif, geçerli bir tutar olmalıdır.");

        string? currency = null;
        if (!string.IsNullOrWhiteSpace(input.Currency))
        {
            currency = NormalizeCode(input.Currency);
            if (currency is null)
                return Invalid("Para birimi tam 3 harf olmalıdır (örn. USD).");
        }

        var departure = DateTime.SpecifyKind(departureInput, DateTimeKind.Unspecified);
        var arrival = DateTime.SpecifyKind(arrivalInput, DateTimeKind.Unspecified);
        var departureDate = DateOnly.FromDateTime(departure);

        var exists = await db.UserFlights.AnyAsync(
            x => x.UserId == userId && x.FlightNumber == flightNumber && x.DepartureDate == departureDate,
            cancellation);
        if (exists)
            return Duplicate();

        // Flights satırı kullanıcılar arasında ortaktır; yalnızca numara, gün ve rota birebir aynıysa yeniden kullanılır.
        var flight = await db.Flights
            .Where(f => f.FlightNumber == flightNumber && f.FlightDate == departureDate
                        && f.Origin == origin && f.Destination == destination)
            .OrderBy(f => f.Id)
            .FirstOrDefaultAsync(cancellation);
        var isNewFlight = flight is null;
        flight ??= new Flight
        {
            FlightNumber = flightNumber,
            FlightDate = departureDate,
            Origin = origin,
            Destination = destination
        };

        var userFlight = new UserFlight
        {
            UserId = userId,
            Flight = flight,
            FlightNumber = flightNumber,
            DepartureDate = departureDate,
            Airline = airline,
            DepartureTime = departure,
            ArrivalTime = arrival,
            Price = input.Price is { } price ? Math.Round(price, 2, MidpointRounding.AwayFromZero) : null,
            Currency = currency,
            AddedAt = DateTime.UtcNow
        };
        db.UserFlights.Add(userFlight);

        try
        {
            await db.SaveChangesAsync(cancellation);
        }
        catch (DbUpdateException ex) when (ex.InnerException is PostgresException { SqlState: PostgresErrorCodes.UniqueViolation })
        {
            // Aynı anda gelen iki istek: benzersiz indeks ikincisini reddeder.
            db.Entry(userFlight).State = EntityState.Detached;
            if (isNewFlight)
                db.Entry(flight).State = EntityState.Detached;
            return Duplicate();
        }

        return new UserFlightAddResult(UserFlightAddStatus.Added, new UserFlightItem(
            flight.Id, flightNumber, airline, origin, destination, departure, arrival,
            userFlight.Price, currency, userFlight.AddedAt));
    }

    /// <summary>Kullanıcının listesi, kalkış zamanına göre (en yakın tarih önce).</summary>
    public async Task<IReadOnlyList<UserFlightItem>> GetForUserAsync(int userId, CancellationToken cancellation = default) =>
        await db.UserFlights.AsNoTracking()
            .Where(x => x.UserId == userId)
            .OrderBy(x => x.DepartureTime)
            .ThenBy(x => x.FlightNumber)
            .Select(x => new UserFlightItem(
                x.FlightId, x.FlightNumber, x.Airline, x.Flight.Origin, x.Flight.Destination,
                x.DepartureTime, x.ArrivalTime, x.Price, x.Currency, x.AddedAt))
            .ToListAsync(cancellation);

    /// <summary>
    /// Seferi yalnızca bu kullanıcının listesinden siler (ortak Flights satırı kalır).
    /// Kayıt yoksa ya da başkasınınsa false döner.
    /// </summary>
    public async Task<bool> DeleteAsync(int userId, int id, CancellationToken cancellation = default) =>
        await db.UserFlights
            .Where(x => x.UserId == userId && x.FlightId == id)
            .ExecuteDeleteAsync(cancellation) > 0;

    private static UserFlightAddResult Invalid(string error) => new(UserFlightAddStatus.Invalid, Error: error);

    private static UserFlightAddResult Duplicate() => new(UserFlightAddStatus.Duplicate, Error: DuplicateMessage);

    /// <summary>"tk1865", "TK  1865" → "TK 1865"; böylece yazım farkı mükerrer kayda yol açmaz.</summary>
    private static string NormalizeFlightNumber(string value)
    {
        var collapsed = Whitespace().Replace(value.Trim(), " ").ToUpperInvariant();
        return IataFlightNumber().Replace(collapsed, "$1 $2");
    }

    private static string? NormalizeCode(string value)
    {
        var trimmed = value.Trim();
        return trimmed.Length == 3 && trimmed.All(char.IsAsciiLetter)
            ? trimmed.ToUpperInvariant()
            : null;
    }

    [GeneratedRegex(@"\s+")]
    private static partial Regex Whitespace();

    [GeneratedRegex(@"^([A-Z0-9]{2}) ?([0-9]{1,4}[A-Z]?)$")]
    private static partial Regex IataFlightNumber();

    [GeneratedRegex(@"^[A-Z0-9]+( [A-Z0-9]+)?$")]
    private static partial Regex FlightNumberPattern();
}
