using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using UcusTakip.Data.Services;
using UcusTakip.Web.Models;

namespace UcusTakip.Web.Controllers;

[Authorize]
public class NotificationsController(NotificationService notifications, ILogger<NotificationsController> logger) : Controller
{
    private const string DbError = "Veritabanına ulaşılamıyor, lütfen daha sonra tekrar deneyin.";

    [HttpGet]
    public async Task<IActionResult> Index(CancellationToken cancellationToken)
    {
        var model = new NotificationsViewModel();
        try
        {
            model.Notifications = await notifications.GetForUserAsync(UserId, cancellationToken);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "Bildirimler alınamadı.");
            model.ErrorMessage = DbError;
        }

        return View(model);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Read(int id, CancellationToken cancellationToken)
    {
        try
        {
            if (!await notifications.MarkReadAsync(UserId, id, cancellationToken))
                Flash("warning", "Bildirim bulunamadı.");
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "Bildirim okundu yapılamadı.");
            Flash("danger", DbError);
        }

        return RedirectToAction(nameof(Index));
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> ReadAll(CancellationToken cancellationToken)
    {
        try
        {
            await notifications.MarkAllReadAsync(UserId, cancellationToken);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "Bildirimler okundu yapılamadı.");
            Flash("danger", DbError);
        }

        return RedirectToAction(nameof(Index));
    }

    // Kimlik yalnızca oturum çerezinden alınır, formdan değil.
    private int UserId => int.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);

    private void Flash(string type, string message)
    {
        TempData["FlashType"] = type;
        TempData["FlashMessage"] = message;
    }
}
