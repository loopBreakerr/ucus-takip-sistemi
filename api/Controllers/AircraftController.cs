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

    /// <summary>ADSB.lol'dan canlı ADS-B verisiyle, verilen noktanın çevresindeki uçakları getirir.</summary>
    /// <param name="lat">Enlem, -90..90 (örn. 41.26).</param>
    /// <param name="lon">Boylam, -180..180 (örn. 28.74).</param>
    /// <param name="dist">Yarıçap, deniz mili, 1..250 (verilmezse 50).</param>
    /// <response code="200">Yakındaki uçaklar (konumu olmayanlar elenir). Veri en fazla 10 sn önbellekten gelebilir.</response>
    /// <response code="400">Geçersiz lat, lon ya da dist.</response>
    /// <response code="502">ADSB.lol'a ulaşılamadı ya da hata verdi.</response>
    [HttpGet("nearby")]
    [ProducesResponseType<NearbyAircraftResponse>(StatusCodes.Status200OK)]
    [ProducesResponseType(StatusCodes.Status400BadRequest)]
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
            return StatusCode(StatusCodes.Status502BadGateway, new { error = ex.Message });
        }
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
