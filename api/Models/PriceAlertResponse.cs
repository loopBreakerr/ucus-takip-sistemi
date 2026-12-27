using UcusTakip.Data.Services;

namespace UcusTakip.Api.Models;

/// <summary>
/// Fiyat alarmı ve seferin son alarm kontrolünde görülen fiyatı.
/// Sefer henüz kontrol edilmediyse LastPrice, LastCurrency ve LastCheckedAt null olur. LastCheckedAt UTC'dir.
/// </summary>
public record PriceAlertResponse : PriceAlertItem
{
    public PriceAlertResponse(PriceAlertItem alert, PriceCheck? lastCheck) : base(alert)
    {
        LastPrice = lastCheck?.Price;
        LastCurrency = lastCheck?.Currency;
        LastCheckedAt = lastCheck?.CheckedAt;
    }

    public decimal? LastPrice { get; }

    public string? LastCurrency { get; }

    public DateTime? LastCheckedAt { get; }
}
