import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../models/flight_search_response.dart';
import '../models/price_alert.dart';
import '../models/user_flight.dart';
import '../services/aircraft_api_client.dart';
import '../services/alerts_api_client.dart';
import '../services/user_flights_api_client.dart';
import '../theme/sky_palette.dart';
import '../widgets/price_input.dart';
import 'account_screen.dart';
import 'aircraft_map_screen.dart';

enum _AlertFilter {
  all('Tümü'),
  active('Aktif'),
  triggered('Tetiklenen'),
  unconfigured('Alarmsız');

  const _AlertFilter(this.label);

  final String label;
}

class UserFlightsScreen extends StatefulWidget {
  const UserFlightsScreen({
    super.key,
    this.api,
    this.alertsApi,
    this.aircraftApi,
    this.tileProvider,
    this.onSignIn,
    this.onOpenSearch,
  });

  final UserFlightsApiClient? api;
  final AlertsApiClient? alertsApi;
  final AircraftApiClient? aircraftApi;
  final TileProvider? tileProvider;
  final VoidCallback? onSignIn;
  final VoidCallback? onOpenSearch;

  @override
  State<UserFlightsScreen> createState() => _UserFlightsScreenState();
}

class _UserFlightsScreenState extends State<UserFlightsScreen> {
  late final _api = widget.api ?? UserFlightsApiClient();
  late final _alertsApi = widget.alertsApi ?? AlertsApiClient();
  List<UserFlight> _flights = [];
  Map<int, PriceAlert> _alerts = {};
  bool _alertsLoaded = false;
  _AlertFilter _filter = _AlertFilter.all;
  bool _busy = false;
  UserFlightsApiException? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    if (widget.alertsApi == null) _alertsApi.close();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation();
    } on UserFlightsApiException catch (error) {
      _showError(error);
    } on AlertsApiException catch (error) {
      _showError(UserFlightsApiException(error.message, error.statusCode));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showError(UserFlightsApiException error) {
    if (!mounted) return;
    setState(() {
      _error = error;
      if (error.statusCode == 401) {
        _flights = [];
        _alerts = {};
        _alertsLoaded = false;
      }
    });
  }

  Future<void> _load() => _run(() async {
    setState(() => _alertsLoaded = false);
    final flights = await _api.list();
    if (!mounted) return;
    setState(() {
      _flights = flights;
      if (flights.isEmpty) {
        _alerts = {};
        _alertsLoaded = true;
      }
    });
    if (flights.isNotEmpty) await _loadAlerts();
  });

  Future<void> _loadAlerts() async {
    final alerts = await _alertsApi.priceAlerts();
    if (!mounted) return;
    final byFlight = <int, PriceAlert>{};
    for (final alert in alerts) {
      final current = byFlight[alert.userFlightId];
      if (current == null || (!current.isActive && alert.isActive)) {
        byFlight[alert.userFlightId] = alert;
      }
    }
    setState(() {
      _alerts = byFlight;
      _alertsLoaded = true;
    });
  }

  Future<void> _createAlert(UserFlight flight, double price) => _run(() async {
    try {
      final alert = await _alertsApi.createPriceAlert(flight.id, price);
      if (!mounted) return;
      setState(() => _alerts[flight.id] = alert);
      // Kurma yanıtında son fiyat yok; güncel listeyi tekrar yükle.
      await _loadAlerts();
    } on AlertsApiException catch (error) {
      if (error.statusCode == 409) await _loadAlerts();
      rethrow;
    }
  });

  Future<void> _deleteAlert(PriceAlert alert) => _run(() async {
    try {
      await _alertsApi.deletePriceAlert(alert.id);
    } on AlertsApiException catch (error) {
      if (error.statusCode != 404) rethrow;
    }
    if (!mounted) return;
    setState(() => _alerts.remove(alert.userFlightId));
    await _loadAlerts();
  });

  Future<void> _signIn() async {
    if (await AccountScreen.signIn(context) == true && mounted) await _load();
  }

  Future<void> _delete(UserFlight flight) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${flight.flightNumber} silinsin mi?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _run(() async {
      try {
        await _api.delete(flight.id);
      } on UserFlightsApiException catch (error) {
        if (error.statusCode == 404) _removeFromList(flight.id);
        rethrow;
      }
      _removeFromList(flight.id);
    });
  }

  void _removeFromList(int id) {
    if (mounted) {
      setState(
        () => _flights = _flights.where((flight) => flight.id != id).toList(),
      );
    }
  }

  String _schedule(DateTime time) => time.year == 1
      ? 'Saat bilgisi yok'
      : '${MaterialLocalizations.of(context).formatShortDate(time)} · ${displayTime(time)}';

  void _track(UserFlight flight) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => AircraftMapScreen.track(
          flightNumber: flight.flightNumber,
          api: widget.aircraftApi,
          tileProvider: widget.tileProvider,
        ),
      ),
    );
  }

  static const _sunInk = Color(0xFF805000);
  static const _sunFill = Color(0xFFFFF3D8);

  Widget _flightCard(UserFlight flight) {
    final theme = Theme.of(context);
    final price = flight.price;
    final alert = _alertsLoaded ? _alerts[flight.id] : null;
    final status = switch (alert) {
      PriceAlert(isTriggered: true) => 'Hedefe ulaştı',
      PriceAlert(isActive: true) => 'Aktif',
      PriceAlert() => 'Pasif',
      null => null,
    };
    return Card.outlined(
      key: ValueKey(flight.id),
      margin: EdgeInsets.zero,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: SkyPalette.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: SkyPalette.tint,
                  foregroundColor: SkyPalette.primary,
                  child: Icon(Icons.flight_takeoff_rounded, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${flight.from} → ${flight.to}',
                        style: theme.textTheme.titleLarge?.copyWith(
                          color: SkyPalette.ink,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        [
                          flight.flightNumber,
                          if (flight.airline.isNotEmpty) flight.airline,
                        ].join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: SkyPalette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '${flight.flightNumber} seferini sil',
                  onPressed: _busy ? null : () => _delete(flight),
                  color: SkyPalette.muted,
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Kalkış · ${_schedule(flight.departureTime)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: SkyPalette.muted,
              ),
            ),
            Text(
              'Varış · ${_schedule(flight.arrivalTime)}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: SkyPalette.muted,
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [SkyPalette.tint, _sunFill],
                ),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 8,
                children: [
                  _priceColumn(
                    'Kaydedilen fiyat',
                    price == null
                        ? '—'
                        : [
                            price.toStringAsFixed(2),
                            ?flight.currency,
                          ].join(' '),
                    SkyPalette.primary,
                  ),
                  if (alert != null)
                    _priceColumn(
                      'Hedef fiyat',
                      '${alert.targetPrice.toStringAsFixed(2)} ${alert.currency}',
                      _sunInk,
                    ),
                ],
              ),
            ),
            if (alert != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
                child: Text(
                  alert.lastPriceText,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: SkyPalette.muted,
                  ),
                ),
              ),
            if (_alertsLoaded && alert?.isActive != true) ...[
              const SizedBox(height: 12),
              _TargetPriceForm(
                enabled: !_busy,
                onSubmit: (price) => _createAlert(flight, price),
              ),
            ],
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                if (alert != null && status != null)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 5,
                        ),
                        decoration: const ShapeDecoration(
                          shape: StadiumBorder(),
                          color: _sunFill,
                        ),
                        child: Text(
                          status,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: _sunInk,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Alarmı kaldır',
                        onPressed: _busy ? null : () => _deleteAlert(alert),
                        color: _sunInk,
                        icon: const Icon(
                          Icons.notifications_off_outlined,
                          size: 19,
                        ),
                      ),
                    ],
                  ),
                TextButton.icon(
                  onPressed: _busy ? null : () => _track(flight),
                  icon: const Icon(Icons.my_location_rounded, size: 17),
                  label: const Text('Canlı takip et'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _priceColumn(String label, String value, Color color) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelMedium?.copyWith(color: SkyPalette.muted),
        ),
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }

  Widget _metric({
    required String label,
    required int value,
    required IconData icon,
    required Color background,
    required Color ink,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(17),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(icon, size: 19, color: ink),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(color: ink),
              ),
              Text(
                '$value',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: SkyPalette.ink,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _notice({
    required String title,
    required String message,
    String? actionLabel,
    VoidCallback? onPressed,
  }) {
    final theme = Theme.of(context);
    return Card.outlined(
      color: Colors.white,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: const BorderSide(color: SkyPalette.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                color: SkyPalette.ink,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: SkyPalette.muted,
                ),
              ),
            ),
            if (actionLabel != null && onPressed != null) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: onPressed,
                icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                iconAlignment: IconAlignment.end,
                label: Text(actionLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool _matchesFilter(UserFlight flight) {
    final alert = _alerts[flight.id];
    return switch (_filter) {
      _AlertFilter.all => true,
      _AlertFilter.active => alert?.isActive == true,
      _AlertFilter.triggered => alert?.isTriggered == true,
      _AlertFilter.unconfigured => alert == null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = _error;
    final needsLogin = error?.statusCode == 401;
    final flights = (_alertsLoaded ? _flights.where(_matchesFilter) : _flights)
        .toList();
    final alarms = _alerts.values;
    return Scaffold(
      backgroundColor: SkyPalette.canvas,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: _sunFill,
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.notifications_active_outlined,
                                color: _sunInk,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Alarmlarım',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: SkyPalette.ink,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (widget.onSignIn case final openAccount?)
                              IconButton.filledTonal(
                                onPressed: openAccount,
                                tooltip: 'Hesabım',
                                icon: const Icon(Icons.person_outline_rounded),
                              ),
                            IconButton(
                              tooltip: 'Listeyi yenile',
                              onPressed: _busy || needsLogin ? null : _load,
                              icon: const Icon(Icons.refresh_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (_busy) const LinearProgressIndicator(),
                        if (error != null) ...[
                          _notice(
                            title: needsLogin
                                ? 'Alarmlarını görmek için giriş yap'
                                : 'İşlem tamamlanamadı',
                            message: error.message,
                            actionLabel: needsLogin ? 'Giriş yap' : null,
                            onPressed: needsLogin
                                ? widget.onSignIn ?? _signIn
                                : null,
                          ),
                          const SizedBox(height: 12),
                        ],
                        if (_alertsLoaded) ...[
                          Row(
                            children: [
                              Expanded(
                                child: _metric(
                                  label: 'Aktif alarm',
                                  value: alarms
                                      .where((alert) => alert.isActive)
                                      .length,
                                  icon: Icons.notifications_active_outlined,
                                  background: SkyPalette.tint,
                                  ink: SkyPalette.primary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: _metric(
                                  label: 'Hedefe ulaştı',
                                  value: alarms
                                      .where((alert) => alert.isTriggered)
                                      .length,
                                  icon: Icons.price_change_outlined,
                                  background: _sunFill,
                                  ink: _sunInk,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (_flights.isNotEmpty) ...[
                          Text(
                            'Takip listesi',
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: SkyPalette.ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (_alertsLoaded)
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                for (final filter in _AlertFilter.values)
                                  ChoiceChip(
                                    label: Text(filter.label),
                                    selected: _filter == filter,
                                    onSelected: (selected) {
                                      if (selected) {
                                        setState(() => _filter = filter);
                                      }
                                    },
                                  ),
                              ],
                            ),
                        ],
                        if (!_busy && error == null && _flights.isEmpty)
                          _notice(
                            title: 'Henüz kayıtlı sefer yok',
                            message: 'Bilet Ara’dan bir sefer kaydet, ardından burada hedef fiyatını belirle.',
                            actionLabel: 'Bilet Ara',
                            onPressed: widget.onOpenSearch,
                          ),
                        if (!_busy && _flights.isNotEmpty && flights.isEmpty)
                          _notice(
                            title: 'Bu filtrede sefer yok',
                            message: 'Tüm kayıtlı seferlerini takip listesinde görebilirsin.',
                            actionLabel: 'Tümünü göster',
                            onPressed: () =>
                                setState(() => _filter = _AlertFilter.all),
                          ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                  sliver: SliverList.separated(
                    itemCount: flights.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (_, index) => _flightCard(flights[index]),
                    findItemIndexCallback: (key) {
                      final index = flights.indexWhere(
                        (flight) => ValueKey(flight.id) == key,
                      );
                      return index < 0 ? null : index;
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TargetPriceForm extends StatefulWidget {
  const _TargetPriceForm({required this.enabled, required this.onSubmit});

  final bool enabled;
  final ValueChanged<double> onSubmit;

  @override
  State<_TargetPriceForm> createState() => _TargetPriceFormState();
}

class _TargetPriceFormState extends State<_TargetPriceForm> {
  final _formKey = GlobalKey<FormState>();
  late double _price;

  void _submit() {
    final form = _formKey.currentState!;
    if (!form.validate()) return;
    form.save();
    FocusScope.of(context).unfocus();
    widget.onSubmit(_price);
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          PriceInput(
            label: 'Hedef fiyat',
            enabled: widget.enabled,
            onSaved: (price) => _price = price,
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: widget.enabled ? _submit : null,
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFFFE2A1),
              foregroundColor: const Color(0xFF704400),
            ),
            icon: const Icon(Icons.add_alert_outlined),
            label: const Text('Alarm kur'),
          ),
        ],
      ),
    );
  }
}
