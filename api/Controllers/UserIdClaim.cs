using System.Security.Claims;

namespace UcusTakip.Api.Controllers;

public static class UserIdClaim
{
    /// <summary>Kimlik yalnızca JWT'deki "sub" alanından alınır (MapInboundClaims kapalı).</summary>
    public static bool TryGetUserId(this ClaimsPrincipal user, out int userId) =>
        int.TryParse(user.FindFirst("sub")?.Value, out userId);
}
