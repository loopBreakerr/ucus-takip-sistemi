using System.Text.Json;
using System.Text.Json.Serialization;

namespace UcusTakip.Api.Models;

// ADSB.lol GET /v2/lat/{lat}/lon/{lon}/dist/{dist} cevabı (docs/samples/adsblol_ist.json);
// GET /v2/callsign/{callsign} aynı yapıdadır (docs/samples/adsblol_callsign.json).
// Yalnızca kullandığımız alanlar okunur; geri kalanlar yok sayılır.
public class AdsbLolResponse
{
    /// <summary>Uçak listesi.</summary>
    [JsonPropertyName("ac")]
    public List<AdsbLolAircraft>? Aircraft { get; set; }

    /// <summary>Bölgedeki toplam uçak sayısı (ADSB.lol hesabı).</summary>
    [JsonPropertyName("total")]
    public int? Total { get; set; }
}

public class AdsbLolAircraft
{
    /// <summary>ICAO 24-bit adres (hex), örn. "4bb20e".</summary>
    [JsonPropertyName("hex")]
    public string? Hex { get; set; }

    /// <summary>Çağrı kodu; sonunda boşluk dolgusu olur ("THY92A  ").</summary>
    [JsonPropertyName("flight")]
    public string? Flight { get; set; }

    /// <summary>Tescil, örn. "TC-LPN".</summary>
    [JsonPropertyName("r")]
    public string? Registration { get; set; }

    /// <summary>ICAO uçak tipi, örn. "A21N".</summary>
    [JsonPropertyName("t")]
    public string? Type { get; set; }

    /// <summary>Barometrik irtifa (feet): sayı ya da "ground" metni.</summary>
    [JsonPropertyName("alt_baro")]
    public JsonElement? AltBaro { get; set; }

    /// <summary>Geometrik irtifa (feet); alt_baro yoksa yedek.</summary>
    [JsonPropertyName("alt_geom")]
    public JsonElement? AltGeom { get; set; }

    /// <summary>Yer hızı (knot); bazı uçaklarda hiç yoktur.</summary>
    [JsonPropertyName("gs")]
    public double? GroundSpeed { get; set; }

    /// <summary>Gerçek rota açısı (derece); bazı uçaklarda yoktur.</summary>
    [JsonPropertyName("track")]
    public double? Track { get; set; }

    /// <summary>Konumlardan hesaplanan rota; track yoksa kullanılır.</summary>
    [JsonPropertyName("calc_track")]
    public double? CalcTrack { get; set; }

    [JsonPropertyName("lat")]
    public double? Lat { get; set; }

    [JsonPropertyName("lon")]
    public double? Lon { get; set; }
}
