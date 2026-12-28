import 'package:flutter/material.dart';

import '../models/flight_notification.dart';
import '../models/flight_search_response.dart';
import '../services/alerts_api_client.dart';
import '../theme/sky_palette.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.api,
    required this.onSignIn,
    required this.onUnreadCount,
  });

  final AlertsApiClient api;
  final VoidCallback onSignIn;
  final ValueChanged<int> onUnreadCount;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<FlightNotification> _notifications = [];
  AlertsApiException? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload([Future<void> Function()? update]) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (update != null) await update();
      final notifications = await widget.api.notifications();
      if (!mounted) return;
      setState(() => _notifications = notifications);
      widget.onUnreadCount(notifications.where((item) => !item.isRead).length);
    } on AlertsApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        if (error.statusCode == 401) _notifications = [];
      });
      if (error.statusCode == 401) widget.onUnreadCount(0);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = _error;
    final needsLogin = error?.statusCode == 401;
    final unread = _notifications.where((item) => !item.isRead).length;
    return Scaffold(
      backgroundColor: SkyPalette.canvas,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const CircleAvatar(
                              backgroundColor: SkyPalette.tint,
                              foregroundColor: SkyPalette.primary,
                              child: Icon(Icons.notifications_outlined),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Bildirimler',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: SkyPalette.ink,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            IconButton.filledTonal(
                              tooltip: 'Hesabım',
                              onPressed: widget.onSignIn,
                              icon: const Icon(Icons.person_outline_rounded),
                            ),
                            IconButton(
                              tooltip: 'Bildirimleri yenile',
                              onPressed: _busy || needsLogin ? null : _reload,
                              icon: const Icon(Icons.refresh_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (_busy) const LinearProgressIndicator(),
                        if (unread > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: SkyPalette.tint,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '$unread okunmamış',
                                  style: const TextStyle(
                                    color: SkyPalette.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: _busy
                                      ? null
                                      : () => _reload(widget.api.readAll),
                                  icon: const Icon(
                                    Icons.done_all_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Tümünü okundu say'),
                                ),
                              ],
                            ),
                          ),
                        if (error != null)
                          _notice(
                            icon: needsLogin
                                ? Icons.lock_outline_rounded
                                : Icons.error_outline_rounded,
                            title: needsLogin
                                ? 'Bildirimlerini görmek için giriş yap'
                                : 'Bildirimler yüklenemedi',
                            message: needsLogin ? null : error.message,
                            action: needsLogin ? 'Giriş yap' : 'Tekrar dene',
                            onPressed: needsLogin ? widget.onSignIn : _reload,
                          )
                        else if (!_busy && _notifications.isEmpty)
                          _notice(
                            icon: Icons.notifications_none_rounded,
                            title: 'Henüz bildirimin yok.',
                            message: 'Bir fiyat alarmı hedefe ulaştığında bildirim burada görünür.',
                          ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  sliver: SliverList.separated(
                    itemCount: _notifications.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, index) =>
                        _notificationCard(_notifications[index]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _notice({
    required IconData icon,
    required String title,
    String? message,
    String? action,
    VoidCallback? onPressed,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _panel(Colors.white),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: SkyPalette.primary),
          const SizedBox(height: 8),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (message != null) ...[
            const SizedBox(height: 4),
            Text(message, style: const TextStyle(color: SkyPalette.muted)),
          ],
          if (action != null) ...[
            const SizedBox(height: 8),
            FilledButton.tonal(onPressed: onPressed, child: Text(action)),
          ],
        ],
      ),
    );
  }

  BoxDecoration _panel(Color color) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(20),
    border: Border.all(color: SkyPalette.border),
  );

  Widget _notificationCard(FlightNotification item) {
    final theme = Theme.of(context);
    return Card.outlined(
      margin: EdgeInsets.zero,
      color: item.isRead ? Colors.white : const Color(0xFFE7F5FD),
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: SkyPalette.border),
        borderRadius: BorderRadius.circular(20),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: item.isRead ? SkyPalette.canvas : Colors.white,
          foregroundColor: item.isRead ? SkyPalette.muted : SkyPalette.primary,
          child: Icon(
            item.isRead
                ? Icons.notifications_outlined
                : Icons.notifications_active_outlined,
          ),
        ),
        title: Text(
          item.message,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: SkyPalette.ink,
            fontWeight: item.isRead ? FontWeight.w500 : FontWeight.w800,
          ),
        ),
        subtitle: Text(
          '${displayDate(item.createdAt)} · ${displayTime(item.createdAt)}',
          style: theme.textTheme.bodySmall?.copyWith(color: SkyPalette.muted),
        ),
        trailing: item.isRead
            ? null
            : IconButton.filledTonal(
                tooltip: 'Okundu say',
                onPressed: _busy
                    ? null
                    : () => _reload(() => widget.api.readNotification(item.id)),
                icon: const Icon(Icons.done_rounded, size: 18),
              ),
      ),
    );
  }
}
