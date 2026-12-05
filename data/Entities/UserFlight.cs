namespace UcusTakip.Data.Entities;

/// <summary>Kullanıcının takip ettiği uçuş (birleşik anahtar: UserId + FlightId).</summary>
public class UserFlight
{
    public int UserId { get; set; }
    public ApplicationUser User { get; set; } = null!;

    public int FlightId { get; set; }
    public Flight Flight { get; set; } = null!;

    public DateTime AddedAt { get; set; } = DateTime.UtcNow;

    /// <summary>Flight.FlightNumber kopyası; (kullanıcı, sefer no, kalkış günü) benzersizliği için.</summary>
    public string FlightNumber { get; set; } = string.Empty;

    /// <summary>Kalkış günü (Flight.FlightDate kopyası).</summary>
    public DateOnly DepartureDate { get; set; }

    public string Airline { get; set; } = string.Empty;

    /// <summary>Kalkış havalimanının yerel saati (saat dilimi bilgisi tutulmaz).</summary>
    public DateTime DepartureTime { get; set; }

    /// <summary>Varış havalimanının yerel saati.</summary>
    public DateTime ArrivalTime { get; set; }

    /// <summary>Kayıt anındaki fiyat; bilinmiyorsa boş.</summary>
    public decimal? Price { get; set; }

    public string? Currency { get; set; }
}
