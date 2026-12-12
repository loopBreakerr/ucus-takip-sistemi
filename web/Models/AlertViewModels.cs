using System.Globalization;
using System.Text.RegularExpressions;
using UcusTakip.Data.Services;

namespace UcusTakip.Web.Models;

/// <summary>Formdan gelen USD tutarı. Sunucu kültüründen bağımsız: "220", "220.5" ve "220,50" kabul edilir.</summary>
public static partial class PriceInput
{
    public const string Error = "0'dan büyük bir sayı girin (örn. 220 ya da 220,50; binlik ayırıcı kullanmayın).";

    public static bool TryParse(string? text, out decimal price)
    {
        price = 0;
        var value = text?.Trim() ?? "";
        // En fazla iki ondalık: "1.250" yazan biri 1,25 USD'lik alarm kurmuş olmasın.
        return Pattern().IsMatch(value)
            && decimal.TryParse(value.Replace(',', '.'), NumberStyles.AllowDecimalPoint, CultureInfo.InvariantCulture, out price)
            && price > 0;
    }

    [GeneratedRegex(@"^[0-9]{1,6}([.,][0-9]{1,2})?$")]
    private static partial Regex Pattern();
}

/// <summary>_PriceAlert parçasının modeli: listedeki bir sefer, varsa alarmı ve son kontrol edilen fiyat.</summary>
public record PriceAlertCell(UserFlightItem Flight, PriceAlertItem? Alert, PriceCheck? LastCheck);

public class AdminAlertsViewModel
{
    public IReadOnlyList<UcusTakip.Data.Pricing.PriceOverrideItem> Overrides { get; set; } = [];
    public string? ErrorMessage { get; set; }
}
