using System.Globalization;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using UcusTakip.Data;
using UcusTakip.Web.Models;

namespace UcusTakip.Web.Controllers;

[Authorize(Roles = "Admin")]
public class AdminController(AppDbContext db, IConfiguration configuration, ILogger<AdminController> logger) : Controller
{
    private const int DefaultMonthlyLimit = 200;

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
}
