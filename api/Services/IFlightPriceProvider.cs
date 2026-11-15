using UcusTakip.Api.Models;

namespace UcusTakip.Api.Services;

public interface IFlightPriceProvider
{
    /// <summary>Cevaptaki "source" alanı (örn. "simulated", "serpapi"). Yedekli sağlayıcıda SearchAsync sonrası gerçekte kullanılan kaynağı gösterir.</summary>
    string Source { get; }

    Task<IReadOnlyList<FlightOffer>> SearchAsync(string from, string to, DateOnly date);
}
