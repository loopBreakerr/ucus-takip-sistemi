using System.Collections.Concurrent;

namespace UcusTakip.Api.Services;

/// <summary>
/// Demo için geçici sahte fiyatlar (sefer numarası + tarih). Yalnızca bellekte tutulur;
/// API yeniden başlayınca silinir.
/// </summary>
public class PriceOverrideStore
{
    private readonly ConcurrentDictionary<(string FlightNumber, DateOnly Date), decimal> _prices = new();

    public void Set(string flightNumber, DateOnly date, decimal price) => _prices[Key(flightNumber, date)] = price;

    public bool Remove(string flightNumber, DateOnly date) => _prices.TryRemove(Key(flightNumber, date), out _);

    public bool TryGet(string flightNumber, DateOnly date, out decimal price) =>
        _prices.TryGetValue(Key(flightNumber, date), out price);

    /// <summary>"TK 1865", "tk1865" aynı seferdir.</summary>
    public static string Normalize(string flightNumber) =>
        string.Concat(flightNumber.Where(c => !char.IsWhiteSpace(c))).ToUpperInvariant();

    private static (string, DateOnly) Key(string flightNumber, DateOnly date) => (Normalize(flightNumber), date);
}
