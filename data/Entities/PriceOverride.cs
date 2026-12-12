namespace UcusTakip.Data.Entities;

/// <summary>Demo için yöneticinin tanımladığı geçici sahte fiyat (USD). Kaldırılana kadar geçerlidir.</summary>
public class PriceOverride
{
    public int Id { get; set; }

    /// <summary>Boşluksuz ve büyük harf, ör. TK1865.</summary>
    public string FlightNumber { get; set; } = string.Empty;

    public DateOnly TravelDate { get; set; }

    public decimal Price { get; set; }

    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;
}
