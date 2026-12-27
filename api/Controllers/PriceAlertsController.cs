using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using UcusTakip.Api.Models;
using UcusTakip.Data.Services;

namespace UcusTakip.Api.Controllers;

[ApiController]
[Route("api/pricealerts")]
[Authorize]
[ModelStateAsError]
[ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
[ProducesResponseType<ErrorResponse>(StatusCodes.Status401Unauthorized)]
public class PriceAlertsController(PriceAlertService alerts) : ControllerBase
{
    private const string InvalidSession = "Oturum geçersiz, lütfen tekrar giriş yapın.";

    /// <summary>Giriş yapan kullanıcının alarmları, sefer bilgisi ve son kontrol edilen fiyatla.</summary>
    [HttpGet]
    [ProducesResponseType<IReadOnlyList<PriceAlertResponse>>(StatusCodes.Status200OK)]
    public async Task<IActionResult> List(CancellationToken cancellation)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized(new ErrorResponse(InvalidSession));

        var items = await alerts.GetForUserAsync(userId, cancellation);
        var lastChecks = await alerts.GetLastChecksAsync(userId, cancellation);

        return Ok(items.Select(a => new PriceAlertResponse(a, lastChecks.GetValueOrDefault(a.UserFlightId))));
    }

    /// <summary>Uçuş listesindeki bir sefere hedef fiyat (USD) koyar.</summary>
    /// <response code="201">Kurulan alarm.</response>
    /// <response code="400">Geçersiz hedef fiyat, eksik alan ya da kalkışı geçmiş sefer.</response>
    /// <response code="404">Listede böyle bir sefer yok.</response>
    /// <response code="409">Bu sefer için zaten aktif bir alarm var.</response>
    [HttpPost]
    [ProducesResponseType<PriceAlertItem>(StatusCodes.Status201Created)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status400BadRequest)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status404NotFound)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status409Conflict)]
    public async Task<IActionResult> Add([FromBody] AddPriceAlertRequest request, CancellationToken cancellation)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized(new ErrorResponse(InvalidSession));

        var result = await alerts.AddAsync(userId, request.UserFlightId, request.TargetPrice, cancellation);
        return result.Status switch
        {
            PriceAlertAddStatus.Added => StatusCode(StatusCodes.Status201Created, result.Item),
            PriceAlertAddStatus.FlightNotFound => NotFound(new ErrorResponse(result.Error!)),
            PriceAlertAddStatus.Duplicate => Conflict(new ErrorResponse(result.Error!)),
            _ => BadRequest(new ErrorResponse(result.Error!))
        };
    }

    /// <summary>Alarmı siler.</summary>
    /// <response code="204">Silindi.</response>
    /// <response code="404">Böyle bir alarm yok (başkasının alarmı da 404 döner).</response>
    [HttpDelete("{id:int}")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Delete(int id, CancellationToken cancellation)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized(new ErrorResponse(InvalidSession));

        return await alerts.DeleteAsync(userId, id, cancellation)
            ? NoContent()
            : NotFound(new ErrorResponse("Alarm bulunamadı."));
    }
}
