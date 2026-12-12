namespace UcusTakip.Api.Models;

/// <summary>POST api/pricealerts gövdesi. userFlightId, uçuş listesindeki seferin id değeridir.</summary>
public record AddPriceAlertRequest(int? UserFlightId, decimal? TargetPrice);

/// <summary>POST api/admin/price-override gövdesi. Date biçimi yyyy-MM-dd.</summary>
public record PriceOverrideRequest(string? FlightNumber, DateOnly? Date, decimal? Price);
