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
    private const int MaxFlightNumberLength = 10;
    private const string FlightNumberError = "'flightNumber' zorunludur (en fazla 10 karakter, örn. TK 1865).";

    /// <summary>Alarm kontrolünü şimdi çalıştırır.</summary>
    [HttpPost("alerts/check")]
    [ProducesResponseType<AlertCheckResult>(StatusCodes.Status200OK)]
    public async Task<IActionResult> Check(CancellationToken cancellation) =>
        Ok(await checker.RunAsync(cancellation));

    /// <summary>Bir sefer için geçici sahte fiyat (USD) tanımlar. API yeniden başlayınca silinir.</summary>
    [HttpPost("price-override")]
    [ProducesResponseType<PriceOverrideRequest>(StatusCodes.Status200OK)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status400BadRequest)]
    public IActionResult SetOverride([FromBody] PriceOverrideRequest request)
    {
        if (!IsValidFlightNumber(request.FlightNumber))
            return BadRequest(new ErrorResponse(FlightNumberError));
        if (request.Date is not { } date)
            return BadRequest(new ErrorResponse("'date' zorunludur (yyyy-MM-dd)."));
        if (request.Price is not > 0)
            return BadRequest(new ErrorResponse("'price' sıfırdan büyük olmalıdır."));

        overrides.Set(request.FlightNumber!, date, request.Price.Value);
        return Ok(request);
    }

    /// <summary>Geçici sahte fiyatı kaldırır.</summary>
    /// <response code="204">Kaldırıldı.</response>
    /// <response code="404">Bu sefer ve tarih için sahte fiyat yok.</response>
    [HttpDelete("price-override")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status400BadRequest)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status404NotFound)]
    public IActionResult RemoveOverride([FromQuery] string? flightNumber, [FromQuery] string? date)
    {
        if (!IsValidFlightNumber(flightNumber))
            return BadRequest(new ErrorResponse(FlightNumberError));
        if (!DateOnly.TryParseExact(date, "yyyy-MM-dd", CultureInfo.InvariantCulture, DateTimeStyles.None, out var day))
            return BadRequest(new ErrorResponse("'date' yyyy-MM-dd biçiminde olmalıdır."));

        return overrides.Remove(flightNumber!, day)
            ? NoContent()
            : NotFound(new ErrorResponse("Bu sefer ve tarih için sahte fiyat yok."));
    }

    private static bool IsValidFlightNumber(string? value) =>
        !string.IsNullOrWhiteSpace(value) && value.Trim().Length <= MaxFlightNumberLength;
}
