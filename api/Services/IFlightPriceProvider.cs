using UcusTakip.Api.Models;

namespace UcusTakip.Api.Services;

public interface IFlightPriceProvider
{
    /// <summary>Cevaptaki "source" alanı (örn. "simulated", "serpapi").</summary>
    string Source { get; }

    Task<IReadOnlyList<FlightOffer>> SearchAsync(string from, string to, DateOnly date);
}
