using UcusTakip.Data.Services;

namespace UcusTakip.Web.Models;

public class NotificationsViewModel
{
    public IReadOnlyList<NotificationItem> Notifications { get; set; } = [];
    public string? ErrorMessage { get; set; }
}
