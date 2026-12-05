namespace UcusTakip.Data.Services;

/// <summary>Listeye eklenecek sefer. Doğrulama <see cref="UserFlightService"/> içinde yapılır.</summary>
public record NewUserFlight(
    string? FlightNumber,
    string? Airline,
    string? From,
    string? To,
    DateTime? DepartureTime,
    DateTime? ArrivalTime,
    decimal? Price,
    string? Currency);

/// <summary>
/// Kullanıcının listesindeki bir sefer. Id, seferin Flights tablosundaki kimliğidir
/// (kullanıcı başına benzersiz); silme bu değerle yapılır.
/// </summary>
public record UserFlightItem(
    int Id,
    string FlightNumber,
    string Airline,
    string From,
    string To,
    DateTime DepartureTime,
    DateTime ArrivalTime,
    decimal? Price,
    string? Currency,
    DateTime AddedAt);

public enum UserFlightAddStatus
{
    Added,
    Invalid,
    Duplicate
}

/// <summary>Added ise Item dolu; diğer durumlarda Error kullanıcıya gösterilebilecek mesajdır.</summary>
public record UserFlightAddResult(UserFlightAddStatus Status, UserFlightItem? Item = null, string? Error = null);
