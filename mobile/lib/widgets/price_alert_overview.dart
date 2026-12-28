import 'package:flutter/material.dart';

import '../models/price_alert.dart';
import '../services/account_api_client.dart';
import '../services/alerts_api_client.dart';
import '../theme/sky_palette.dart';

class PriceAlertOverview extends StatefulWidget {
  const PriceAlertOverview({
    super.key,
    required this.api,
    required this.onOpenSaved,
    required this.onSignIn,
  });

  final AlertsApiClient api;
  final VoidCallback onOpenSaved;
  final VoidCallback onSignIn;

  @override
  State<PriceAlertOverview> createState() => _PriceAlertOverviewState();
}

class _PriceAlertOverviewState extends State<PriceAlertOverview> {
  late Future<List<PriceAlert>> _alerts;
  static const _amberInk = Color(0xFF794500);

  @override
  void initState() {
    super.initState();
    _alerts = widget.api.priceAlerts();
    AccountApiClient.sessionChanges.addListener(_refresh);
  }

  @override
  void dispose() {
    AccountApiClient.sessionChanges.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() => setState(() => _alerts = widget.api.priceAlerts());

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFF6DE), Colors.white],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color(0xFFF3E2B4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(13),
                  color: const Color(0xFFFFE6A9),
                ),
                child: const Icon(
                  Icons.notifications_active_outlined,
                  color: _amberInk,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Fiyat alarmlarım',
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: SkyPalette.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FutureBuilder<List<PriceAlert>>(
            future: _alerts,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator(
                  semanticsLabel: 'Fiyat alarmları yükleniyor',
                );
              }

              final error = snapshot.error;
              if (error is AlertsApiException && error.statusCode == 401) {
                return _status(
                  'Hedef fiyatına ulaşıldığında bildirim almak için giriş yap.',
                  'Giriş yap',
                  widget.onSignIn,
                );
              }
              if (snapshot.hasError) {
                return _status(
                  'Fiyat alarmları yüklenemedi.',
                  'Tekrar dene',
                  _refresh,
                );
              }

              final active = snapshot.requireData
                  .where((alert) => alert.isActive)
                  .toList();
              if (active.isEmpty) {
                return _status(
                  'Kaydettiğin bir sefer için Alarmlarım’dan hedef fiyat belirleyebilirsin.',
                  'Alarmlarımı aç',
                  widget.onOpenSaved,
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${active.length} aktif alarm',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: _amberInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final alert in active.take(2)) _alertRow(alert),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton.icon(
                      onPressed: widget.onOpenSaved,
                      label: const Text('Alarmları yönet'),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                      iconAlignment: IconAlignment.end,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _status(String message, String action, VoidCallback onPressed) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          message,
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: SkyPalette.muted),
        ),
        const SizedBox(height: 6),
        OutlinedButton.icon(
          onPressed: onPressed,
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: Color(0xFFECD7A0)),
            foregroundColor: _amberInk,
          ),
          label: Text(action),
          icon: const Icon(Icons.arrow_forward_rounded, size: 16),
          iconAlignment: IconAlignment.end,
        ),
      ],
    );
  }

  Widget _alertRow(PriceAlert alert) {
    final route = switch ((alert.from, alert.to)) {
      (final String from, final String to) => '$from → $to',
      _ => null,
    };
    final label = [?alert.flightNumber, ?route].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 8,
        runSpacing: 2,
        children: [
          Text(label.isEmpty ? 'Kayıtlı sefer' : label),
          Text(
            'Hedef · ${alert.targetPrice.toStringAsFixed(2)} ${alert.currency}',
            style: const TextStyle(
              color: _amberInk,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
