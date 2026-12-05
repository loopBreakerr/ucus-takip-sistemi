using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using UcusTakip.Api.Models;
using UcusTakip.Data.Services;

namespace UcusTakip.Api.Controllers;

[ApiController]
[Route("api/userflights")]
[Authorize]
[ModelStateAsError]
[ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
[ProducesResponseType<ErrorResponse>(StatusCodes.Status401Unauthorized)]
public class UserFlightsController(UserFlightService userFlights) : ControllerBase
{
    private const string InvalidSession = "Oturum geçersiz, lütfen tekrar giriş yapın.";

    /// <summary>Giriş yapan kullanıcının uçuş listesi, kalkış zamanına göre sıralı.</summary>
    [HttpGet]
    [ProducesResponseType<IReadOnlyList<UserFlightItem>>(StatusCodes.Status200OK)]
    public async Task<IActionResult> List(CancellationToken cancellation)
    {
        if (!TryGetUserId(out var userId))
            return Unauthorized(new ErrorResponse(InvalidSession));

        return Ok(await userFlights.GetForUserAsync(userId, cancellation));
    }

    /// <summary>Listeye sefer ekler. Saatler havalimanı yerel saatidir; price ve currency boş olabilir.</summary>
    /// <response code="201">Eklenen kayıt. Silmek için id değeri kullanılır.</response>
    /// <response code="400">Eksik ya da geçersiz alan.</response>
    /// <response code="409">Aynı sefer numarası aynı kalkış gününde zaten listede.</response>
    [HttpPost]
    [ProducesResponseType<UserFlightItem>(StatusCodes.Status201Created)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status400BadRequest)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status409Conflict)]
    public async Task<IActionResult> Add([FromBody] AddUserFlightRequest request, CancellationToken cancellation)
    {
        if (!TryGetUserId(out var userId))
            return Unauthorized(new ErrorResponse(InvalidSession));

        // .DateTime: gönderilen saat dilimi eki yok sayılır, yazılan saat aynen saklanır.
        var result = await userFlights.AddAsync(userId, new NewUserFlight(
            request.FlightNumber, request.Airline, request.From, request.To,
            request.DepartureTime?.DateTime, request.ArrivalTime?.DateTime,
            request.Price, request.Currency), cancellation);

        return result.Status switch
        {
            UserFlightAddStatus.Added => StatusCode(StatusCodes.Status201Created, result.Item),
            UserFlightAddStatus.Duplicate => Conflict(new ErrorResponse(result.Error!)),
            _ => BadRequest(new ErrorResponse(result.Error!))
        };
    }

    /// <summary>Seferi kullanıcının listesinden siler.</summary>
    /// <response code="204">Silindi.</response>
    /// <response code="404">Listede böyle bir kayıt yok (başkasının kaydı da 404 döner).</response>
    [HttpDelete("{id:int}")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Delete(int id, CancellationToken cancellation)
    {
        if (!TryGetUserId(out var userId))
            return Unauthorized(new ErrorResponse(InvalidSession));

        return await userFlights.DeleteAsync(userId, id, cancellation)
            ? NoContent()
            : NotFound(new ErrorResponse("Kayıt bulunamadı."));
    }

    // Kimlik yalnızca JWT'deki "sub" alanından alınır (MapInboundClaims kapalı).
    private bool TryGetUserId(out int userId) => int.TryParse(User.FindFirst("sub")?.Value, out userId);

    /// <summary>
    /// Bozuk JSON ya da okunamayan alanlarda varsayılan ProblemDetails yerine { "error": ... } döner.
    /// Order, [ApiController]'ın kendi model doğrulama filtresinden (-2000) önce çalışmasını sağlar.
    /// </summary>
    private sealed class ModelStateAsErrorAttribute : ActionFilterAttribute
    {
        public ModelStateAsErrorAttribute() => Order = -3000;

        public override void OnActionExecuting(ActionExecutingContext context)
        {
            if (!context.ModelState.IsValid)
                context.Result = new BadRequestObjectResult(new ErrorResponse(
                    "İstek gövdesi okunamadı. Alan biçimlerini kontrol edin (zaman örneği: 2026-12-15T08:30:00)."));
        }
    }
}
