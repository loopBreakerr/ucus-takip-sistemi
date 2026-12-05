namespace UcusTakip.Api.Models;

/// <summary>POST api/userflights gövdesi. Alanlar boş bırakılabilir tiptedir; doğrulama serviste yapılır.</summary>
public record AddUserFlightRequest(
    string? FlightNumber,
    string? Airline,
    string? From,
    string? To,
    DateTimeOffset? DepartureTime,
    DateTimeOffset? ArrivalTime,
    decimal? Price,
    string? Currency);

/// <summary>Hata cevabı: { "error": "..." }</summary>
public record ErrorResponse(string Error);
