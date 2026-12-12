using Microsoft.Extensions.DependencyInjection;
using UcusTakip.Data.Alerts;
using UcusTakip.Data.Pricing;
using UcusTakip.Data.Services;

namespace UcusTakip.Data;

public static class PriceAlertSetup
{
    /// <summary>api ve web için ortak kayıt. AppDbContext ayrıca eklenmiş olmalıdır.</summary>
    public static IServiceCollection AddPriceAlerts(this IServiceCollection services) =>
        services.AddScoped<PriceAlertService>()
            .AddScoped<NotificationService>();

    /// <summary>
    /// Alarm kontrolü ve fiyat kaynağı (api ve web ortak). Değerler Alerts:Provider, Alerts:IntervalHours ve
    /// Flights:CacheHours ayarlarıdır. AppDbContext ayrıca eklenmiş olmalıdır.
    /// </summary>
    public static IServiceCollection AddAlertChecks(
        this IServiceCollection services, string? provider, double? intervalHours, double? cacheHours)
    {
        services.AddSingleton<PriceOverrideStore>();
        services.AddSingleton<SimulatedPriceProvider>();
        services.AddSingleton(AlertOptions.From(provider, intervalHours, cacheHours));
        return services.AddScoped<AlertPriceSource>().AddScoped<AlertCheckService>();
    }
}
