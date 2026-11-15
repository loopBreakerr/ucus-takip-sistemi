using Microsoft.AspNetCore.Mvc;
using UcusTakip.Web.Models;
using UcusTakip.Web.Services;

namespace UcusTakip.Web.Controllers;

public class FlightsController(FlightApiClient apiClient) : Controller
{
    // GET /Flights                          → boş form (tarih varsayılan: yarın)
    // GET /Flights?From=IST&To=FCO&Date=... → form + sonuç
    public async Task<IActionResult> Index(FlightSearchViewModel model, CancellationToken cancellationToken)
    {
        if (!Request.Query.Any())
        {
            model.Date = DateOnly.FromDateTime(DateTime.Today.AddDays(1));
            return View(model);
        }

        model.Searched = true;

        if (model.Date is null)
        {
            model.ErrorMessage = "Lütfen geçerli bir tarih seçin.";
            return View(model);
        }

        var outcome = await apiClient.SearchAsync(
            model.From?.Trim() ?? "", model.To?.Trim() ?? "", model.Date.Value, cancellationToken);

        model.Result = outcome.Response;
        model.ErrorMessage = outcome.Error;
        model.ServiceUnavailable = outcome.ServiceUnavailable;

        if (outcome.Response is not null)
        {
            // API büyük harfe çevirdiği kodları forma da öyle yansıt.
            model.From = outcome.Response.From;
            model.To = outcome.Response.To;
        }

        return View(model);
    }

    // GET /Flights/Details?From=IST&To=FCO&Date=2026-12-30&FlightNumber=TK%201861
    // Aynı aramayı API'den yeniden çeker (API tarafında önbellek olduğu için ek maliyet yok) ve seferi bulur.
    public async Task<IActionResult> Details(
        string? from, string? to, DateOnly? date, string? flightNumber, CancellationToken cancellationToken)
    {
        from = from?.Trim().ToUpperInvariant();
        to = to?.Trim().ToUpperInvariant();
        flightNumber = flightNumber?.Trim();

        // Geçersiz/eksik parametre: arama sayfasına (boş form) yönlendir.
        if (!IsAirportCode(from) || !IsAirportCode(to) || date is null || string.IsNullOrWhiteSpace(flightNumber))
            return RedirectToAction(nameof(Index));

        var model = new FlightDetailsViewModel
        {
            From = from!, To = to!, Date = date.Value, FlightNumber = flightNumber
        };

        var outcome = await apiClient.SearchAsync(from!, to!, date.Value, cancellationToken);

        if (outcome.Response is null)
        {
            model.ErrorMessage = outcome.Error ?? "Sefer bilgisi alınamadı.";
            model.ServiceUnavailable = outcome.ServiceUnavailable;
            Response.StatusCode = outcome.ServiceUnavailable ? StatusCodes.Status503ServiceUnavailable : StatusCodes.Status400BadRequest;
            return View(model);
        }

        model.Source = FlightFormat.EffectiveSource(outcome.Response);
        var wanted = FlightFormat.NormalizeFlightNumber(flightNumber);
        model.Flight = outcome.Response.Flights
            .FirstOrDefault(f => FlightFormat.NormalizeFlightNumber(f.FlightNumber) == wanted);

        if (model.Flight is null)
        {
            model.ErrorMessage = $"{flightNumber} numaralı sefer bu arama sonuçlarında bulunamadı. " +
                                 "Seferler değişmiş ya da kaldırılmış olabilir; aramayı yenileyin.";
            Response.StatusCode = StatusCodes.Status404NotFound;
        }

        return View(model);
    }

    private static bool IsAirportCode(string? code) =>
        code is { Length: 3 } && code.All(char.IsAsciiLetter);
}
