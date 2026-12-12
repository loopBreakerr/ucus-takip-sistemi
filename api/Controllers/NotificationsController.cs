using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using UcusTakip.Api.Models;
using UcusTakip.Data.Services;

namespace UcusTakip.Api.Controllers;

[ApiController]
[Route("api/notifications")]
[Authorize]
[ResponseCache(NoStore = true, Location = ResponseCacheLocation.None)]
[ProducesResponseType<ErrorResponse>(StatusCodes.Status401Unauthorized)]
public class NotificationsController(NotificationService notifications) : ControllerBase
{
    private const string InvalidSession = "Oturum geçersiz, lütfen tekrar giriş yapın.";

    /// <summary>Giriş yapan kullanıcının bildirimleri, yeniden eskiye.</summary>
    [HttpGet]
    [ProducesResponseType<IReadOnlyList<NotificationItem>>(StatusCodes.Status200OK)]
    public async Task<IActionResult> List(CancellationToken cancellation)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized(new ErrorResponse(InvalidSession));

        return Ok(await notifications.GetForUserAsync(userId, cancellation));
    }

    /// <summary>Okunmamış bildirim sayısı: { "count": 2 }.</summary>
    [HttpGet("unread-count")]
    [ProducesResponseType(StatusCodes.Status200OK)]
    public async Task<IActionResult> UnreadCount(CancellationToken cancellation)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized(new ErrorResponse(InvalidSession));

        return Ok(new { count = await notifications.GetUnreadCountAsync(userId, cancellation) });
    }

    /// <summary>Bir bildirimi okundu yapar.</summary>
    /// <response code="204">Okundu (zaten okunmuşsa da).</response>
    /// <response code="404">Böyle bir bildirim yok (başkasınınki de 404 döner).</response>
    [HttpPost("{id:int}/read")]
    [ProducesResponseType(StatusCodes.Status204NoContent)]
    [ProducesResponseType<ErrorResponse>(StatusCodes.Status404NotFound)]
    public async Task<IActionResult> Read(int id, CancellationToken cancellation)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized(new ErrorResponse(InvalidSession));

        return await notifications.MarkReadAsync(userId, id, cancellation)
            ? NoContent()
            : NotFound(new ErrorResponse("Bildirim bulunamadı."));
    }

    /// <summary>Tüm bildirimleri okundu yapar: { "updated": 2 }.</summary>
    [HttpPost("read-all")]
    [ProducesResponseType(StatusCodes.Status200OK)]
    public async Task<IActionResult> ReadAll(CancellationToken cancellation)
    {
        if (!User.TryGetUserId(out var userId))
            return Unauthorized(new ErrorResponse(InvalidSession));

        return Ok(new { updated = await notifications.MarkAllReadAsync(userId, cancellation) });
    }
}
