using Microsoft.Extensions.DependencyInjection;
using UcusTakip.Data.Services;

namespace UcusTakip.Data;

public static class PriceAlertSetup
{
    /// <summary>api ve web için ortak kayıt. AppDbContext ayrıca eklenmiş olmalıdır.</summary>
    public static IServiceCollection AddPriceAlerts(this IServiceCollection services) =>
        services.AddScoped<PriceAlertService>()
            .AddScoped<NotificationService>();
}
