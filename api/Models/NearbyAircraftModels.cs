namespace UcusTakip.Api.Models;

/// <summary>Yakındaki bir uçak. Bilinmeyen alanlar null gelir; yerdeki uçakta altitudeFeet 0, onGround true'dur.</summary>
public record NearbyAircraft(
    string Hex,
    string? Callsign,
    string? Registration,
    string? Type,
    double Latitude,
    double Longitude,
    int? AltitudeFeet,
    double? GroundSpeedKnots,
    double? HeadingDegrees,
    bool OnGround);

/// <summary>GET api/aircraft/callsign/{callsign} cevabı.</summary>
public record CallsignAircraftResponse(bool Found, NearbyAircraft Aircraft);

/// <summary>GET api/aircraft/by-flight cevabı. SearchedCallsign, sefer numarasından üretilip sorgulanan çağrı kodudur.</summary>
public record FlightAircraftResponse(bool Found, string SearchedCallsign, NearbyAircraft Aircraft);

/// <summary>by-flight 404 cevabı: hata mesajı ve sorgulanan çağrı kodu.</summary>
public record FlightAircraftNotFound(string Error, string SearchedCallsign);

/// <summary>GET api/aircraft/nearby cevabı. FetchedAt, verinin ADSB.lol'dan alındığı andır (önbellekteyse eski olabilir).</summary>
public record NearbyAircraftResponse(
    int Count,
    DateTimeOffset FetchedAt,
    IReadOnlyList<NearbyAircraft> Aircraft);
