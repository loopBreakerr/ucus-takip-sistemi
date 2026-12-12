using System.Globalization;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using UcusTakip.Data;
using UcusTakip.Data.Alerts;
using UcusTakip.Data.Pricing;
using UcusTakip.Web.Models;

namespace UcusTakip.Web.Controllers;

[Authorize(Roles = "Admin")]
public class AdminController(
    AppDbContext db,
    AlertCheckService checker,
    PriceOverrideStore overrides,
    IConfiguration configuration,
    ILogger<AdminController> logger) : Controller
{
    private const int DefaultMonthlyLimit = 200;
    private const string DbError = "Veritabanına ulaşılamıyor, lütfen daha sonra tekrar deneyin.";
    private const string DateFormat = "yyyy-MM-dd";

    [HttpGet]
    public async Task<IActionResult> Users(CancellationToken cancellationToken)
    {
        var model = new AdminUsersViewModel
        {
            SerpApiLimit = Math.Max(0, configuration.GetValue<int?>("Flights:MonthlyLimit") ?? DefaultMonthlyLimit)
        };

        // Kullanıcı listesi ve kota göstergesi birbirinden bağımsız hata verir; biri diğerini bozmaz.
        try
        {
            var users = await db.Users.AsNoTracking().OrderBy(u => u.Id).ToListAsync(cancellationToken);
            var roleMap = await (from ur in db.UserRoles
                                 join r in db.Roles on ur.RoleId equals r.Id
                                 select new { ur.UserId, RoleName = r.Name })
                .ToListAsync(cancellationToken);

            model.Users = users.Select(u => new AdminUserRow
            {
                Id = u.Id,
                Email = u.Email ?? string.Empty,
                Roles = string.Join(", ", roleMap.Where(x => x.UserId == u.Id).Select(x => x.RoleName).Order())
            }).ToList();
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "Kullanıcı listesi alınamadı.");
            model.UsersError = "Veritabanına ulaşılamıyor, kullanıcı listesi alınamadı.";
        }

        try
        {
            // Satır yoksa bu ay henüz SerpApi isteği atılmamıştır: 0.
            var month = DateTime.UtcNow.ToString("yyyy-MM", CultureInfo.InvariantCulture);
            model.SerpApiUsage = await db.ApiUsages.AsNoTracking()
                .Where(u => u.Month == month)
                .Select(u => u.RequestCount)
                .FirstOrDefaultAsync(cancellationToken);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "SerpApi kullanım sayacı okunamadı.");
            model.SerpApiUsage = null;
        }

        return View(model);
    }

    [HttpGet]
    public async Task<IActionResult> Alerts(CancellationToken cancellationToken)
    {
        var model = new AdminAlertsViewModel();
        try
        {
            model.Overrides = await overrides.ListAsync(cancellationToken);
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "Sahte fiyatlar alınamadı.");
            model.ErrorMessage = DbError;
        }

        return View(model);
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> CheckAlerts(CancellationToken cancellationToken)
    {
        try
        {
            var result = await checker.RunAsync(cancellationToken);
            Flash(result.Failed > 0 ? "warning" : "success",
                $"Kontrol tamamlandı: {result.Checked} alarm bakıldı, {result.Triggered} tetiklendi " +
                $"(yeniden kurulan {result.Rearmed}, atlanan {result.Skipped}, pasifleşen {result.Deactivated}, hata {result.Failed}).");
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "Alarm kontrolü çalıştırılamadı.");
            Flash("danger", "Alarm kontrolü çalıştırılamadı. " + DbError);
        }

        return RedirectToAction(nameof(Alerts));
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> SetOverride(string? flightNumber, string? date, string? price, CancellationToken cancellationToken)
    {
        if (!PriceOverrideStore.IsValidFlightNumber(flightNumber))
            return Invalid("Sefer numarası zorunludur (en fazla 10 karakter, örn. TK 1865).");
        if (!TryParseDate(date, out var day))
            return Invalid("Geçerli bir tarih seçin.");
        if (!PriceInput.TryParse(price, out var amount) || !PriceOverrideStore.IsValidPrice(amount))
            return Invalid($"Fiyat için {PriceInput.Error}");

        try
        {
            await overrides.SetAsync(flightNumber!, day, amount, cancellationToken);
            Flash("success", $"Sahte fiyat kaydedildi: {PriceOverrideStore.Normalize(flightNumber!)}, " +
                             $"{day.ToString("dd.MM.yyyy", CultureInfo.InvariantCulture)}, {FlightFormat.Price(amount, "USD")}.");
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "Sahte fiyat kaydedilemedi.");
            Flash("danger", DbError);
        }

        return RedirectToAction(nameof(Alerts));

        IActionResult Invalid(string message)
        {
            Flash("danger", message);
            return RedirectToAction(nameof(Alerts));
        }
    }

    [HttpPost, ValidateAntiForgeryToken]
    public async Task<IActionResult> RemoveOverride(string? flightNumber, string? date, CancellationToken cancellationToken)
    {
        try
        {
            if (PriceOverrideStore.IsValidFlightNumber(flightNumber) && TryParseDate(date, out var day)
                && await overrides.RemoveAsync(flightNumber!, day, cancellationToken))
                Flash("success", "Sahte fiyat kaldırıldı.");
            else
                Flash("warning", "Sahte fiyat bulunamadı.");
        }
        catch (Exception ex) when (ex is not OperationCanceledException)
        {
            logger.LogWarning(ex, "Sahte fiyat kaldırılamadı.");
            Flash("danger", DbError);
        }

        return RedirectToAction(nameof(Alerts));
    }

    private static bool TryParseDate(string? value, out DateOnly date) =>
        DateOnly.TryParseExact(value, DateFormat, CultureInfo.InvariantCulture, DateTimeStyles.None, out date);

    private void Flash(string type, string message)
    {
        TempData["FlashType"] = type;
        TempData["FlashMessage"] = message;
    }
}
