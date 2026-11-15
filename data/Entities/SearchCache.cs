namespace UcusTakip.Data.Entities;

/// <summary>Gerçek sağlayıcıdan (SerpApi) gelen arama sonucunun önbelleği. (Origin, Destination, TravelDate) benzersizdir.</summary>
public class SearchCache
{
    public int Id { get; set; }

    public string Origin { get; set; } = string.Empty;

    public string Destination { get; set; } = string.Empty;

    public DateOnly TravelDate { get; set; }

    /// <summary>Uçuş listesinin JSON'u (FlightOffer dizisi). Boş liste de geçerlidir.</summary>
    public string ResponseJson { get; set; } = "[]";

    /// <summary>Sonucun sağlayıcıdan alındığı an (UTC).</summary>
    public DateTime FetchedAt { get; set; } = DateTime.UtcNow;
}
