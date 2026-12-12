using System.Globalization;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using UcusTakip.Api.Models;
using UcusTakip.Api.Services;
using UcusTakip.Data;

namespace UcusTakip.Api.Controllers;

/// <summary>Demo uçları: alarm kontrolünü elle çalıştırma ve geçici sahte fiyat. Yalnızca yönetici.</summary>
[ApiController]
[Route("api/admin")]
[Authorize(Roles = IdentitySetup.AdminRole)]
[ModelStateAsError(Message = "İstek gövdesi okunamadı. Alan biçimlerini kontrol edin (tarih örneği: 2026-12-15).")]
[ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
[ProducesResponseType<ErrorResponse>(StatusCodes.Status401Unauthorized)]
[ProducesResponseType(StatusCodes.Status403Forbidden)]
public class AdminAlertsController(AlertCheckService checker, PriceOverrideStore overrides) : ControllerBase
{
    private const string FlightNumberError = "'flightNumber' zorunludur (en fazla 10 karakter, örn. TK 1865).";

    /// <summary>Alarm kontrolünü şimdi çalıştırır.</summary>
    [HttpPost("alerts/check")]
    [ProducesResponseType<AlertCheckResult>(StatusCodes.Status200OK)]
    public async Task<IActionResult> Check(CancellationToken cancellation) =>
        Ok(await checker.RunAsync(cancellation));

    /// <summary>Bir sefer için geçici sahte fiyat (USD) tanımlar. Kaldırılana kadar geçerlidir.</summary>
    [HttpPost("price-override")]
    [ProducesResponseType<PriceOverrideRequest>(StatusCodes.Status200OK)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status400BadRequest)]
    public async Task<IActionResult> SetOverride([FromBody] PriceOverrideRequest request, CancellationToken cancellation)
    {
        if (!PriceOverrideStore.IsValidFlightNumber(request.FlightNumber))
            return BadRequest(new ErrorResponse(FlightNumberError));
        if (request.Date is not { } date)
            return BadRequest(new ErrorResponse("'date' zorunludur (yyyy-MM-dd)."));
        if (request.Price is not { } price || !PriceOverrideStore.IsValidPrice(price))
            return BadRequest(new ErrorResponse("'price' sıfırdan büyük, geçerli bir tutar olmalıdır."));

        await overrides.SetAsync(request.FlightNumber!, date, price, cancellation);
        return Ok(request);
    }

    /// <summary>Geçici sahte fiyatı kaldırır.</summary>
    /// <response code="204">Kaldırıldı.</response>
    /// <response code="404">Bu sefer ve tarih için sahte fiyat yok.</response>
    [HttpDelete("price-override")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status400BadRequest)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> RemoveOverride(
        [FromQuery] string? flightNumber, [FromQuery] string? date, CancellationToken cancellation)
    {
        if (!PriceOverrideStore.IsValidFlightNumber(flightNumber))
            return BadRequest(new ErrorResponse(FlightNumberError));
        if (!DateOnly.TryParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var day))
            return BadRequest(new ErrorResponse("'date' yyyy-MM-dd biçiminde olmalıdır."));

        return await overrides.RemoveAsync(flightNumber!, day, cancellation)
            ? NoContent()
            : NotFound(new ErrorResponse("Bu sefer ve tarih için sahte fiyat yok."));
    }
}
