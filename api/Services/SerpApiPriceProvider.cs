using System.Globalization;
using System.Text.Json;
using UcusTakip.Api.Models;

namespace UcusTakip.Api.Services;

/// <summary>SerpApi anahtarı (User Secrets: SerpApi:Key). Hiçbir yere loglanmaz.</summary>
public record SerpApiOptions(string Key);

/// <summary>Uçuş servisine ulaşılamadığında fırlatılır; mesaj kullanıcıya gösterilebilir, ham sağlayıcı hatası içermez.</summary>
public class FlightProviderException(string message, Exception? inner = null) : Exception(message, inner);

/// <summary>
/// SerpApi Google Flights sağlayıcısı. Yalnızca aktarmasız (tek segmentli) seçenekleri döndürür,
/// çünkü seferler canlı uçak eşleştirmesinde sefer numarasıyla aranacak.
/// </summary>
public class SerpApiPriceProvider(
    HttpClient httpClient,
    SerpApiOptions options,
    ILogger<SerpApiPriceProvider> logger) : IFlightPriceProvider
{
    private const string UnavailableMessage = "Uçuş servisine şu an ulaşılamıyor.";
    private const string Currency = "USD";

    public string Source => "serpapi";

    public async Task<IReadOnlyList<FlightOffer>> SearchAsync(string from, string to, DateOnly date)
    {
        // Adres api_key içerir: loglanmaz, hata mesajlarına yazılmaz.
        var query = new Dictionary<string, string>
        {
            ["engine"] = "google_flights",
            ["departure_id"] = from,
            ["arrival_id"] = to,
            ["outbound_date"] = date.ToString("yyyy-MM-dd", CultureInfo.InvariantCulture),
            ["type"] = "2",
            ["currency"] = Currency,
            ["hl"] = "en",
            ["api_key"] = options.Key
        };
        var url = "search.json?" + string.Join("&", query.Select(p => $"{p.Key}={Uri.EscapeDataString(p.Value)}"));

        string body;
        try
        {
            using var response = await httpClient.GetAsync(url);
            body = await response.Content.ReadAsStringAsync();

            if (!response.IsSuccessStatusCode)
            {
                logger.LogWarning("SerpApi HTTP hatası döndürdü: {StatusCode}. {Detail}",
                    (int)response.StatusCode, SafeErrorDetail(body));
                throw new FlightProviderException(UnavailableMessage);
            }
        }
        catch (FlightProviderException)
        {
            throw;
        }
        catch (TaskCanceledException ex)
        {
            logger.LogWarning("SerpApi isteği zaman aşımına uğradı ({ExceptionType}).", ex.GetType().Name);
            throw new FlightProviderException(UnavailableMessage, ex);
        }
        catch (HttpRequestException ex)
        {
            logger.LogWarning("SerpApi isteği başarısız oldu ({ExceptionType}).", ex.GetType().Name);
            throw new FlightProviderException(UnavailableMessage, ex);
        }

        try
        {
            return Parse(body);
        }
        catch (JsonException ex)
        {
            logger.LogWarning("SerpApi cevabı çözümlenemedi ({ExceptionType}).", ex.GetType().Name);
            throw new FlightProviderException(UnavailableMessage, ex);
        }
    }

    private IReadOnlyList<FlightOffer> Parse(string body)
    {
        using var doc = JsonDocument.Parse(body);
        var root = doc.RootElement;

        if (root.ValueKind != JsonValueKind.Object)
            throw new JsonException("Beklenmeyen cevap biçimi.");

        if (root.TryGetProperty("error", out var errorElement))
        {
            var error = errorElement.ValueKind == JsonValueKind.String ? errorElement.GetString() : null;

            // Sonuç yoksa SerpApi 200 + "error" döndürür; bu bir hata değil, boş liste demektir.
            if (error is not null && error.Contains("any results", StringComparison.OrdinalIgnoreCase))
                return [];

            logger.LogWarning("SerpApi hata döndürdü. {Detail}", Redact(error));
            throw new FlightProviderException(UnavailableMessage);
        }

        var byFlightNumber = new Dictionary<string, FlightOffer>(StringComparer.OrdinalIgnoreCase);

        foreach (var listName in new[] { "best_flights", "other_flights" })
        {
            if (!root.TryGetProperty(listName, out var list) || list.ValueKind != JsonValueKind.Array)
                continue;

            foreach (var option in list.EnumerateArray())
            {
                var offer = ToOffer(option);
                if (offer is null) continue;

                // Aynı sefer numarası birden fazla gelirse en ucuzu kalır.
                if (!byFlightNumber.TryGetValue(offer.FlightNumber, out var existing) || offer.Price < existing.Price)
                    byFlightNumber[offer.FlightNumber] = offer;
            }
        }

        return byFlightNumber.Values.OrderBy(o => o.DepartureTime).ToList();
    }

    private static FlightOffer? ToOffer(JsonElement option)
    {
        if (!option.TryGetProperty("flights", out var segments)
            || segments.ValueKind != JsonValueKind.Array
            || segments.GetArrayLength() != 1) // yalnızca aktarmasız
            return null;

        var segment = segments[0];

        var flightNumber = GetString(segment, "flight_number");
        var airline = GetString(segment, "airline");
        if (string.IsNullOrWhiteSpace(flightNumber) || string.IsNullOrWhiteSpace(airline))
            return null;

        if (!TryGetTime(segment, "departure_airport", out var departure)
            || !TryGetTime(segment, "arrival_airport", out var arrival))
            return null;

        if (!option.TryGetProperty("price", out var priceElement) || !priceElement.TryGetDecimal(out var price))
            return null;

        int duration;
        if (segment.TryGetProperty("duration", out var segDuration) && segDuration.TryGetInt32(out var segMinutes))
            duration = segMinutes;
        else if (option.TryGetProperty("total_duration", out var total) && total.TryGetInt32(out var totalMinutes))
            duration = totalMinutes;
        else
            return null;

        return new FlightOffer(
            flightNumber.Trim(), airline.Trim(), departure, arrival,
            duration, price, Currency, IsSimulated: false);
    }

    private static string? GetString(JsonElement element, string name) =>
        element.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.String
            ? value.GetString()
            : null;

    // SerpApi saatleri yerel saattir, biçim: "2026-12-30 17:30".
    private static bool TryGetTime(JsonElement segment, string airportProperty, out DateTime time)
    {
        time = default;
        return segment.TryGetProperty(airportProperty, out var airport)
            && GetString(airport, "time") is { } text
            && DateTime.TryParseExact(text, "yyyy-MM-dd HH:mm", CultureInfo.InvariantCulture, DateTimeStyles.None, out time);
    }

    /// <summary>Hata gövdesindeki "error" metnini, anahtar içeriyorsa maskeleyerek kısa biçimde verir.</summary>
    private string SafeErrorDetail(string body)
    {
        try
        {
            using var doc = JsonDocument.Parse(body);
            if (doc.RootElement.ValueKind == JsonValueKind.Object)
                return Redact(GetString(doc.RootElement, "error"));
        }
        catch (JsonException)
        {
            // JSON olmayan gövde: ayrıntı yazılmaz.
        }
        return string.Empty;
    }

    private string Redact(string? text)
    {
        if (string.IsNullOrEmpty(text)) return string.Empty;
        if (!string.IsNullOrEmpty(options.Key))
            text = text.Replace(options.Key, "***", StringComparison.Ordinal);
        return text.Length > 200 ? text[..200] : text;
    }
}
