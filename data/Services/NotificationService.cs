using Microsoft.EntityFrameworkCore;

namespace UcusTakip.Data.Services;

public record NotificationItem(int Id, string Message, bool IsRead, DateTime CreatedAt, int? AlertId);

/// <summary>Bildirimler. userId her zaman oturumdan alınır; her sorgu kullanıcıyla sınırlıdır.</summary>
public class NotificationService(AppDbContext db)
{
    /// <summary>Kullanıcının bildirimleri, yeniden eskiye.</summary>
    public async Task<IReadOnlyList<NotificationItem>> GetForUserAsync(int userId, CancellationToken cancellation = default) =>
        await db.Notifications.AsNoTracking()
            .Where(n => n.UserId == userId)
            .OrderByDescending(n => n.CreatedAt)
            .ThenByDescending(n => n.Id)
            .Select(n => new NotificationItem(n.Id, n.Message, n.IsRead, n.CreatedAt, n.AlertId))
            .ToListAsync(cancellation);

    public Task<int> GetUnreadCountAsync(int userId, CancellationToken cancellation = default) =>
        db.Notifications.CountAsync(n => n.UserId == userId && !n.IsRead, cancellation);

    /// <summary>Okundu yapar. Kayıt yoksa ya da başkasınınsa false; zaten okunmuşsa yine true.</summary>
    public async Task<bool> MarkReadAsync(int userId, int id, CancellationToken cancellation = default) =>
        await db.Notifications
            .Where(n => n.UserId == userId && n.Id == id)
            .ExecuteUpdateAsync(set => set.SetProperty(n => n.IsRead, true), cancellation) > 0;

    /// <summary>Okunmamış bildirimlerin hepsini okundu yapar; değişen kayıt sayısını döndürür.</summary>
    public Task<int> MarkAllReadAsync(int userId, CancellationToken cancellation = default) =>
        db.Notifications
            .Where(n => n.UserId == userId && !n.IsRead)
            .ExecuteUpdateAsync(set => set.SetProperty(n => n.IsRead, true), cancellation);
}
