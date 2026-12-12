namespace UcusTakip.Api.Services;

/// <summary>Alarmları açılıştan 1 dakika sonra bir kez, sonra Alerts:IntervalHours aralığıyla kontrol eder.</summary>
public class AlertCheckBackgroundService(
    IServiceScopeFactory scopes,
    AlertOptions options,
    ILogger<AlertCheckBackgroundService> logger) : BackgroundService
{
    private static readonly TimeSpan StartupDelay = TimeSpan.FromMinutes(1);

    protected override async Task ExecuteAsync(CancellationToken stoppingToken)
    {
        try
        {
            await Task.Delay(StartupDelay, stoppingToken);
            while (true)
            {
                await RunOnceAsync(stoppingToken);
                await Task.Delay(options.Interval, stoppingToken);
            }
        }
        catch (OperationCanceledException) when (stoppingToken.IsCancellationRequested)
        {
            // Uygulama kapanıyor.
        }
    }

    // Hata (ör. veritabanı kapalı) servisi durdurmaz; bir sonraki turda yeniden denenir.
    private async Task RunOnceAsync(CancellationToken stoppingToken)
    {
        try
        {
            await using var scope = scopes.CreateAsyncScope();
            var result = await scope.ServiceProvider.GetRequiredService<AlertCheckService>().RunAsync(stoppingToken);
            logger.LogInformation("Alarm kontrolü tamamlandı: {Result}", result);
        }
        catch (Exception ex) when (!stoppingToken.IsCancellationRequested)
        {
            logger.LogError(ex, "Alarm kontrolü başarısız oldu.");
        }
    }
}
