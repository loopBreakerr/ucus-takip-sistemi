using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.Mvc.Filters;
using UcusTakip.Api.Models;

namespace UcusTakip.Api.Controllers;

/// <summary>
/// Bozuk JSON ya da okunamayan alanlarda varsayılan ProblemDetails yerine { "error": ... } döner.
/// Order, [ApiController]'ın kendi model doğrulama filtresinden (-2000) önce çalışmasını sağlar.
/// </summary>
public sealed class ModelStateAsErrorAttribute : ActionFilterAttribute
{
    public ModelStateAsErrorAttribute() => Order = -3000;

    public string Message { get; init; } = "İstek gövdesi okunamadı. Alan biçimlerini kontrol edin.";

    public override void OnActionExecuting(ActionExecutingContext context)
    {
        if (!context.ModelState.IsValid)
            context.Result = new BadRequestObjectResult(new ErrorResponse(Message));
    }
}
