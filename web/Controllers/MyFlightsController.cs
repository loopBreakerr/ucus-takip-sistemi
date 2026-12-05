using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using UcusTakip.Data.Services;
using UcusTakip.Web.Models;

namespace UcusTakip.Web.Controllers;

[Authorize]
public class MyFlightsController(UserFlightService userFlights, ILogger<MyFlightsController> logger) : Controller
{
    private const string DbError = "Veritabanına ulaşılamıyor, lütfen daha sonra tekrar deneyin.";

    [HttpGet]
    public async Task<IActionResult> Index(CancellationToken cancellationToken)
    {
        var model = new MyFlightsViewModel();
        try
        {
            model.Flights = await userFlights.GetForUserAsync(UserId, cancellationToken);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "Uçuş listesi alınamadı.");
            model.ErrorMessage = DbError;
        }

        return View(model);
    }

    // Ziyaretçiye de açık: [Authorize] bu POST adresini ReturnUrl yapardı ve girişten sonra 405 alınırdı.
    // Bunun yerine girişe, geri dönülecek yer olarak düğmenin bulunduğu sayfa verilir.
    [HttpPost, AllowAnonymous, ValidateAntiForgeryToken]
    public async Task<IActionResult> Add(AddFlightForm form, CancellationToken cancellationToken)
    {
        var returnUrl = Url.IsLocalUrl(form.ReturnUrl) ? form.ReturnUrl! : Url.Action("Index", "Flights")!;

        if (User.Identity?.IsAuthenticated != true)
            return RedirectToAction("Login", "Account", new { returnUrl });

        if (!form.TryToNewUserFlight(out var flight))
        {
            Flash("danger", "Fiyat bilgisi okunamadı.");
            return LocalRedirect(returnUrl);
        }

        try
        {
            var result = await userFlights.AddAsync(UserId, flight!, cancellationToken);
            switch (result.Status)
            {
                case UserFlightAddStatus.Added:
                    Flash("success", $"{result.Item!.FlightNumber} listenize eklendi.");
                    break;
                case UserFlightAddStatus.Duplicate:
                    Flash("warning", "Bu sefer zaten listenizde.");
                    break;
                default:
                    Flash("danger", result.Error!);
                    break;
            }
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "Sefer listeye eklenemedi.");
            Flash("danger", DbError);
        }

        return LocalRedirect(returnUrl);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> Remove(int id, CancellationToken cancellationToken)
    {
        try
        {
            if (await userFlights.DeleteAsync(UserId, id, cancellationToken))
                Flash("success", "Sefer listenizden kaldırıldı.");
            else
                Flash("warning", "Kayıt bulunamadı.");
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "Sefer listeden silinemedi.");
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
