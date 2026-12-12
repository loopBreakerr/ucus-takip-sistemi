using System.Security.Claims;
using Microsoft.AspNetCore.Mvc;
using UcusTakip.Data.Services;

namespace UcusTakip.Web.ViewComponents;

/// <summary>Üst menüdeki bildirim zili. Okunmamış sayısı her sayfa yüklenirken hesaplanır.</summary>
public class NotificationBellViewComponent(
    NotificationService notifications, ILogger<NotificationBellViewComponent> logger) : ViewComponent
{
    public async Task<IViewComponentResult> InvokeAsync()
    {
        int? unread = null;
        try
        {
            var userId = int.Parse(UserClaimsPrincipal.FindFirstValue(ClaimTypes.NameIdentifier)!);
            unread = await notifications.GetUnreadCountAsync(userId, HttpContext.RequestAborted);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            // Zil yüzünden sayfa düşmesin: sayı olmadan gösterilir.
            logger.LogWarning(ex, "Okunmamış bildirim sayısı alınamadı.");
        }

        return View(unread);
    }
}
