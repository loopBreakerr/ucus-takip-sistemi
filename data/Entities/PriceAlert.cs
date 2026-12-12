namespace UcusTakip.Data.Entities;

public class PriceAlert
{
    public int Id { get; set; }

    public int UserId { get; set; }
    public ApplicationUser User { get; set; } = null!;

    public string Origin { get; set; } = string.Empty;

    public string Destination { get; set; } = string.Empty;

    public DateOnly TravelDate { get; set; }

    public decimal TargetPrice { get; set; }

    public string? Currency { get; set; }

    public bool IsActive { get; set; } = true;

    public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

    /// <summary>
    /// Alarmın bağlı olduğu, kullanıcının listesindeki sefer (UserFlight = UserId + FlightId).
    /// Boşsa (yalnızca rotaya bağlı kayıt) kontrol edilmez.
    /// </summary>
    public int? FlightId { get; set; }
    public UserFlight? UserFlight { get; set; }

    /// <summary>Bildirim üretildiği an; fiyat yeniden hedefin üstüne çıkınca null olur (alarm kurulu).</summary>
    public DateTime? TriggeredAt { get; set; }

    public ICollection<Notification> Notifications { get; set; } = new List<Notification>();
}
