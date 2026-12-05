using System.Text.RegularExpressions;

namespace UcusTakip.Api.Services;

/// <summary>
/// Sefer numarasındaki IATA havayolu kodunu (TK) ADS-B çağrı kodunun ICAO önekine (THY) çevirir.
/// Bilinen sınırlama: gerçek çağrı kodu her zaman sefer numarasıyla tutmaz (ör. THY92A gibi harfli kodlar);
/// böyle uçuşlar sefer numarasıyla bulunamaz. Bu kapsam dışıdır.
/// Bazı gruplar (FR, U2, W6) bağlı şirketlerinde farklı ICAO öneki kullanır; yalnızca ana önek aranır.
/// </summary>
public static partial class AirlineCodes
{
    private static readonly Dictionary<string, string> IcaoByIata = new(StringComparer.Ordinal)
    {
        ["TK"] = "THY",
        ["PC"] = "PGT",
        ["VF"] = "TKJ",
        ["XQ"] = "SXS",
        ["LH"] = "DLH",
        ["BA"] = "BAW",
        ["AF"] = "AFR",
        ["KL"] = "KLM",
        ["EK"] = "UAE",
        ["QR"] = "QTR",
        ["LX"] = "SWR",
        ["OS"] = "AUA",
        ["AZ"] = "ITY",
        ["IB"] = "IBE",
        ["W6"] = "WZZ",
        ["FR"] = "RYR",
        ["U2"] = "EZY",
        ["AA"] = "AAL",
        ["DL"] = "DAL",
        ["UA"] = "UAL",
        ["SU"] = "AFL",
        ["LO"] = "LOT",
        ["SK"] = "SAS",
        ["AY"] = "FIN",
        ["TP"] = "TAP",
        ["EY"] = "ETD"
    };

    /// <summary>
    /// "TK1865", "TK 1865", "tk1865" → ("TK", "1865"). Numaranın başındaki sıfırlar atılır
    /// (çağrı kodlarında yazılmaz). Biçim uymuyorsa false.
    /// </summary>
    public static bool TryParseFlightNumber(string? text, out string iata, out string number)
    {
        iata = number = string.Empty;
        var match = FlightNumberPattern().Match((text ?? string.Empty).Trim().ToUpperInvariant());
        if (!match.Success)
            return false;

        var digits = match.Groups["digits"].Value.TrimStart('0');
        if (digits.Length == 0)
            return false;

        iata = match.Groups["airline"].Value;
        number = digits + match.Groups["suffix"].Value;
        return true;
    }

    /// <summary>Havayolu tabloda yoksa false.</summary>
    public static bool TryGetCallsignPrefix(string iata, out string icao) =>
        IcaoByIata.TryGetValue(iata, out icao!);

    // Havayolu kodu iki karakter ve en az biri harf (W6, U2 gibi kodlar geçerli).
    [GeneratedRegex(@"^(?<airline>[A-Z][A-Z0-9]|[0-9][A-Z])\s*(?<digits>[0-9]{1,4})(?<suffix>[A-Z]?)$")]
    private static partial Regex FlightNumberPattern();
}
