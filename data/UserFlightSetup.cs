using Microsoft.Extensions.DependencyInjection;
using UcusTakip.Data.Services;

namespace UcusTakip.Data;

public static class UserFlightSetup
{
    /// <summary>api ve web için ortak kayıt. AppDbContext ayrıca eklenmiş olmalıdır.</summary>
    public static IServiceCollection AddUserFlights(this IServiceCollection services) =>
        services.AddScoped<UserFlightService>();
}
