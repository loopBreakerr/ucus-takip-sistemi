import 'package:flutter/material.dart';

import '../models/flight_notification.dart';
import '../models/flight_search_response.dart';
import '../services/alerts_api_client.dart';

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
    final error = _error;
    final needsLogin = error?.statusCode == 401;
    final hasUnread = _notifications.any((item) => !item.isRead);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bildirimler'),
        actions: [
          IconButton(
            tooltip: 'Bildirimleri yenile',
            onPressed: _busy || needsLogin ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (hasUnread)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: _busy
                          ? null
                          : () => _reload(widget.api.readAll),
                      icon: const Icon(Icons.done_all),
                      label: const Text('Tümünü okundu say'),
                    ),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(error.message),
                    ),
                  ),
                if (needsLogin)
                  FilledButton(
                    onPressed: widget.onSignIn,
                    child: const Text('Giriş yap'),
                  )
                else ...[
                  if (!_busy && error == null && _notifications.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Henüz bildirimin yok.'),
                    ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _notifications.length,
                      itemBuilder: (_, index) =>
                          _notificationCard(_notifications[index]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _notificationCard(FlightNotification item) {
    final theme = Theme.of(context);
    return Card.outlined(
      color: item.isRead ? null : theme.colorScheme.primaryContainer,
      child: ListTile(
        leading: Icon(
          item.isRead
              ? Icons.notifications_outlined
              : Icons.notifications_active,
        ),
        title: Text(
          item.message,
          style: item.isRead
              ? null
              : const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${displayDate(item.createdAt)} · ${displayTime(item.createdAt)}',
        ),
        trailing: item.isRead
            ? null
            : IconButton(
                tooltip: 'Okundu say',
                onPressed: _busy
                    ? null
                    : () => _reload(() => widget.api.readNotification(item.id)),
                icon: const Icon(Icons.done),
              ),
      ),
    );
  }
}
