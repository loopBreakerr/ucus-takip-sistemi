using System.Globalization;

namespace UcusTakip.Web.Models;

/// <summary>Uçuş sayfalarında ortak kullanılan biçimlendirme ve kaynak yardımcıları.</summary>
public static class FlightFormat
{
    public const string SourceSerpApi = "serpapi";
    public const string SourceCache = "cache";
    public const string SourceSimulated = "simulated";

    /// <summary>Örn. 160 → "2s 40dk", 120 → "2s", 45 → "45dk".</summary>
    public static string Duration(int minutes)
    {
        var hours = minutes / 60;
        var rest = minutes % 60;
        if (hours == 0) return $"{rest}dk";
        return rest == 0 ? $"{hours}s" : $"{hours}s {rest}dk";
    }

    public static string Price(decimal price, string currency) =>
        $"{price.ToString("0.##", CultureInfo.InvariantCulture)} {currency}";

    /// <summary>Boşlukları atıp büyük harfe çevirir ("tk 1861" ve "TK1861" aynı sayılır).</summary>
    public static string NormalizeFlightNumber(string? value) =>
        new string((value ?? "").Where(c => !char.IsWhiteSpace(c)).ToArray()).ToUpperInvariant();

    /// <summary>"Listede" eşleştirmesi: servisin mükerrer kuralıyla aynı (sefer no + kalkış günü).</summary>
    public static string ListKey(string flightNumber, DateTime departureTime) =>
        $"{NormalizeFlightNumber(flightNumber)}|{departureTime.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture)}";

    /// <summary>Cevaptaki source yoksa seferlerin isSimulated alanından çıkarım yapar; belirsizse null.</summary>
    public static string? EffectiveSource(FlightApiResponse response)
    {
        if (!string.IsNullOrWhiteSpace(response.Source)) return response.Source.Trim().ToLowerInvariant();
        if (response.Flights.Count == 0) return null;
        return response.Flights.Any(f => f.IsSimulated) ? SourceSimulated : null;
    }

    public static bool IsRealData(string? source) => source is SourceSerpApi or SourceCache;
}

public class FlightDetailsViewModel
{
    public string From { get; set; } = string.Empty;
    public string To { get; set; } = string.Empty;
    public DateOnly Date { get; set; }
    public string FlightNumber { get; set; } = string.Empty;

    public FlightOfferDto? Flight { get; set; }
    public string? Source { get; set; }
    public bool InList { get; set; }

    public string? ErrorMessage { get; set; }
    public bool ServiceUnavailable { get; set; }
}
