using System.Globalization;
using Microsoft.AspNetCore.Mvc;
using UcusTakip.Api.Models;
using UcusTakip.Api.Services;

namespace UcusTakip.Api.Controllers;

[ApiController]
[Route("api/aircraft")]
public class AircraftController(NearbyAircraftService nearbyService) : ControllerBase
{
    private const int DefaultDistNm = 50;
    private const int MinDistNm = 1;
    private const int MaxDistNm = 250;
    private const int MinCallsignLength = 2;
    private const int MaxCallsignLength = 8;
    private const string NotVisibleMessage = "Bu çağrı koduyla havada bir uçak görünmüyor.";

    /// <summary>ADSB.lol'dan canlı ADS-B verisiyle, verilen noktanın çevresindeki uçakları getirir.</summary>
    /// <param name="lat">Enlem, -90..90 (örn. 41.26).</param>
    /// <param name="lon">Boylam, -180..180 (örn. 28.74).</param>
    /// <param name="dist">Yarıçap, deniz mili, 1..250 (verilmezse 50).</param>
    /// <response code="200">Yakındaki uçaklar (konumu olmayanlar elenir). Veri en fazla 30 sn önbellekten gelebilir.</response>
    /// <response code="400">Geçersiz lat, lon ya da dist.</response>
    /// <response code="429">ADSB.lol günlük istek sınırı doldu; varsa Retry-After başlığı iletilir.</response>
    /// <response code="502">ADSB.lol'a ulaşılamadı ya da hata verdi.</response>
    [HttpGet("nearby")]
    [ProducesResponseType<NearbyAircraftResponse>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
    [ProducesResponseType(StatusCodes.Status429TooManyRequests)]
    [ProducesResponseType(StatusCodes.Status502BadGateway)]
    public async Task<IActionResult> Nearby(
        [FromQuery] string? lat, [FromQuery] string? lon, [FromQuery] string? dist,
        CancellationToken cancellationToken)
    {
        if (!TryParseCoordinate(lat, -90, 90, out var latitude))
            return BadRequest(new { error = "'lat' parametresi -90 ile 90 arasında bir sayı olmalıdır (örn. 41.26)." });
        if (!TryParseCoordinate(lon, -180, 180, out var longitude))
            return BadRequest(new { error = "'lon' parametresi -180 ile 180 arasında bir sayı olmalıdır (örn. 28.74)." });

        var distNm = DefaultDistNm;
        if (!string.IsNullOrWhiteSpace(dist)
            && (!int.TryParse(dist.Trim(), NumberStyles.Integer, CultureInfo.InvariantCulture, out distNm)
                || distNm is < MinDistNm or > MaxDistNm))
            return BadRequest(new { error = $"'dist' parametresi {MinDistNm} ile {MaxDistNm} arasında bir tam sayı (deniz mili) olmalıdır." });

        try
        {
            var result = await nearbyService.GetNearbyAsync(latitude, longitude, distNm, cancellationToken);
            return Ok(result);
        }
        catch (AdsbLolException ex)
        {
            return AdsbError(ex);
        }
    }

    /// <summary>ADSB.lol'dan, verilen çağrı koduyla şu an yayın yapan uçağı getirir.</summary>
    /// <param name="callsign">ADS-B çağrı kodu, 2-8 harf/rakam; büyük/küçük harf fark etmez (örn. THY661).</param>
    /// <response code="200">Uçak bulundu. Yerdeyse onGround true gelir. Veri en fazla 10 sn önbellekten gelebilir.</response>
    /// <response code="400">Geçersiz çağrı kodu.</response>
    /// <response code="404">Bu çağrı koduyla konumu bilinen bir uçak yok.</response>
    /// <response code="429">ADSB.lol günlük istek sınırı doldu; varsa Retry-After başlığı iletilir.</response>
    /// <response code="502">ADSB.lol'a ulaşılamadı ya da hata verdi.</response>
    [HttpGet("callsign/{callsign}")]
    [ProducesResponseType<CallsignAircraftResponse>(StatusCodes.Status200OK)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status400BadRequest)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status404NotFound)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status429TooManyRequests)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status502BadGateway)]
    public async Task<IActionResult> ByCallsign(string callsign, CancellationToken cancellationToken)
    {
        var code = callsign.Trim();
        if (code.Length is < MinCallsignLength or > MaxCallsignLength || !code.All(char.IsAsciiLetterOrDigit))
            return BadRequest(new ErrorResponse(
                $"Çağrı kodu {MinCallsignLength}-{MaxCallsignLength} harf ya da rakam olmalıdır (örn. THY1)."));

        try
        {
            var aircraft = await nearbyService.FindByCallsignAsync(code.ToUpperInvariant(), cancellationToken);
            return aircraft is null
                ? NotFound(new ErrorResponse(NotVisibleMessage))
                : Ok(new CallsignAircraftResponse(true, aircraft));
        }
        catch (AdsbLolException ex)
        {
            return AdsbError(ex);
        }
    }

    /// <summary>Sefer numarasından çağrı kodu üretip (TK1865 → THY1865) uçağı arar.</summary>
    /// <remarks>
    /// Bilinen sınırlama: gerçek çağrı kodu sefer numarasıyla her zaman tutmaz (ör. THY92A gibi harfli kodlar).
    /// Böyle bir uçuş havada olsa da 404 döner; bu eşleştirme kapsam dışıdır.
    /// </remarks>
    /// <param name="flightNumber">IATA sefer numarası, örn. TK1865 ya da "TK 1865".</param>
    /// <response code="200">Uçak bulundu.</response>
    /// <response code="400">Geçersiz sefer numarası ya da desteklenmeyen havayolu.</response>
    /// <response code="404">Üretilen çağrı koduyla havada bir uçak görünmüyor.</response>
    /// <response code="429">ADSB.lol günlük istek sınırı doldu; varsa Retry-After başlığı iletilir.</response>
    /// <response code="502">ADSB.lol'a ulaşılamadı ya da hata verdi.</response>
    [HttpGet("by-flight")]
    [ProducesResponseType<FlightAircraftResponse>(StatusCodes.Status200OK)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status400BadRequest)]
    [ProducesResponseType<FlightAircraftNotFound>(StatusCodes.Status404NotFound)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status429TooManyRequests)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status502BadGateway)]
    public async Task<IActionResult> ByFlight([FromQuery] string? flightNumber, CancellationToken cancellationToken)
    {
        if (!AirlineCodes.TryParseFlightNumber(flightNumber, out var iata, out var number))
            return BadRequest(new ErrorResponse("'flightNumber' parametresi geçerli bir sefer numarası olmalıdır (örn. TK1865)."));
        if (!AirlineCodes.TryGetCallsignPrefix(iata, out var prefix))
            return BadRequest(new ErrorResponse("Bu havayolu için canlı takip desteklenmiyor."));

        var callsign = prefix + number;
        try
        {
            var aircraft = await nearbyService.FindByCallsignAsync(callsign, cancellationToken);
            return aircraft is null
                ? NotFound(new FlightAircraftNotFound(NotVisibleMessage, callsign))
                : Ok(new FlightAircraftResponse(true, callsign, aircraft));
        }
        catch (AdsbLolException ex)
        {
            return AdsbError(ex);
        }
    }

    // Kota dolması 429, diğer ADSB.lol hataları 502; ikisi de { "error": ... }.
    private ObjectResult AdsbError(AdsbLolException ex)
    {
        if (ex is not AdsbLolRateLimitException limit)
            return StatusCode(StatusCodes.Status502BadGateway, new ErrorResponse(ex.Message));

        if (limit.RetryAfter is { } wait)
            Response.Headers.RetryAfter = ((int)Math.Ceiling(wait.TotalSeconds)).ToString(CultureInfo.InvariantCulture);
        return StatusCode(StatusCodes.Status429TooManyRequests, new ErrorResponse(ex.Message));
    }

    private static bool TryParseCoordinate(string? text, double min, double max, out double value)
    {
        value = 0;
        return !string.IsNullOrWhiteSpace(text)
               && double.TryParse(text.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out value)
               && double.IsFinite(value)
               && value >= min && value <= max;
    }
}
