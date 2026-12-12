using System.Globalization;
using UcusTakip.Data.Services;

namespace UcusTakip.Web.Models;

/// <summary>
/// "Listeme ekle" formunun gizli alanları. Hepsi metin olarak gelir ve kültürden bağımsız okunur
/// (form bağlayıcısı sunucu kültürünü kullanır; tr-TR'de "240.5" yanlış okunurdu).
/// </summary>
public class AddFlightForm
{
    public const string TimeFormat = "yyyy-MM-dd'T'HH:mm:ss";

    public string? FlightNumber { get; set; }
    public string? Airline { get; set; }
    public string? From { get; set; }
    public string? To { get; set; }
    public string? DepartureTime { get; set; }
    public string? ArrivalTime { get; set; }
    public string? Price { get; set; }
    public string? Currency { get; set; }

    /// <summary>İşlemden sonra dönülecek yerel sayfa.</summary>
    public string? ReturnUrl { get; set; }

    /// <summary>Alan doğrulaması UserFlightService'tedir; yalnızca okunamayan fiyat burada reddedilir.</summary>
    public bool TryToNewUserFlight(out NewUserFlight? flight)
    {
        flight = null;
        decimal? price = null;
        if (!string.IsNullOrWhiteSpace(Price))
        {
            if (!decimal.TryParse(Price, NumberStyles.AllowLeadingSign | NumberStyles.AllowDecimalPoint,
                    CultureInfo.InvariantCulture, out var parsed))
                return false;
            price = parsed;
        }

        flight = new NewUserFlight(FlightNumber, Airline, From, To,
            ParseTime(DepartureTime), ParseTime(ArrivalTime), price, Currency);
        return true;
    }

    private static DateTime? ParseTime(string? value) =>
        DateTime.TryParseExact(value, TimeFormat, CultureInfo.InvariantCulture, DateTimeStyles.None, out var time)
            ? time
            : null;
}

/// <summary>_AddToListButton parçasının modeli.</summary>
public record AddToListButtonModel(FlightOfferDto Flight, string From, string To, bool InList);

public class MyFlightsViewModel
{
    public IReadOnlyList<UserFlightItem> Flights { get; set; } = [];

    /// <summary>Anahtar: seferin Id'si. Aktif alarm varsa o, yoksa en son pasifleşen.</summary>
    public IReadOnlyDictionary<int, PriceAlertItem> Alerts { get; set; } = new Dictionary<int, PriceAlertItem>();

    public IReadOnlyDictionary<int, PriceCheck> LastChecks { get; set; } = new Dictionary<int, PriceCheck>();
    public string? ErrorMessage { get; set; }
}
