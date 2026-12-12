namespace UcusTakip.Api.Models;

/// <summary>POST api/pricealerts gövdesi. userFlightId, uçuş listesindeki seferin id değeridir.</summary>
public record AddPriceAlertRequest(int? UserFlightId, decimal? TargetPrice);
