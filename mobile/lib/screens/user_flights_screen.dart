import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../models/flight_search_response.dart';
import '../models/price_alert.dart';
import '../models/user_flight.dart';
import '../services/aircraft_api_client.dart';
import '../services/alerts_api_client.dart';
import '../services/user_flights_api_client.dart';
import '../widgets/price_input.dart';
import 'account_screen.dart';
import 'aircraft_map_screen.dart';

class UserFlightsScreen extends StatefulWidget {
  const UserFlightsScreen({
    super.key,
    this.api,
    this.alertsApi,
    this.aircraftApi,
    this.tileProvider,
    this.onSignIn,
  });

  final UserFlightsApiClient? api;
  final AlertsApiClient? alertsApi;
  final AircraftApiClient? aircraftApi;
  final TileProvider? tileProvider;
  final VoidCallback? onSignIn;

  @override
  State<UserFlightsScreen> createState() => _UserFlightsScreenState();
}

class _UserFlightsScreenState extends State<UserFlightsScreen> {
  late final _api = widget.api ?? UserFlightsApiClient();
  late final _alertsApi = widget.alertsApi ?? AlertsApiClient();
  List<UserFlight> _flights = [];
  Map<int, PriceAlert> _alerts = {};
  bool _alertsLoaded = false;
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
    setState(() => _flights = flights);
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
      // Kurma yanıtında son fiyat yok; liste web'deki gibi yeniden okunur.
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
      : '${displayDate(time)} · ${displayTime(time)}';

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

  Widget _flightCard(UserFlight flight) {
    final price = flight.price;
    final currency = flight.currency;
    final alert = _alertsLoaded ? _alerts[flight.id] : null;
    return Card.outlined(
      key: ValueKey(flight.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(
              '${flight.flightNumber} · ${flight.from} → ${flight.to}',
            ),
            subtitle: Text(
              [
                if (flight.airline.isNotEmpty) flight.airline,
                'Kalkış · ${_schedule(flight.departureTime)}',
                'Varış · ${_schedule(flight.arrivalTime)}',
                if (price != null)
                  [price.toStringAsFixed(2), ?currency].join(' '),
              ].join('\n'),
            ),
            trailing: IconButton(
              tooltip: '${flight.flightNumber} seferini sil',
              onPressed: _busy ? null : () => _delete(flight),
              icon: const Icon(Icons.delete_outline),
            ),
          ),
          if (alert != null)
            ListTile(
              leading: Icon(
                alert.isTriggered
                    ? Icons.notifications_active
                    : Icons.price_change_outlined,
              ),
              title: Text(
                'Hedef fiyat · ${alert.targetPrice.toStringAsFixed(2)} USD',
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    !alert.isActive
                        ? 'Pasif'
                        : alert.isTriggered
                        ? 'Tetiklendi'
                        : 'Aktif',
                  ),
                  Text(alert.lastPriceText),
                ],
              ),
              trailing: IconButton(
                tooltip: 'Alarmı kaldır',
                onPressed: _busy ? null : () => _deleteAlert(alert),
                icon: const Icon(Icons.notifications_off_outlined),
              ),
            ),
          if (_alertsLoaded && alert?.isActive != true)
            _TargetPriceForm(
              enabled: !_busy,
              onSubmit: (price) => _createAlert(flight, price),
            ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 8, bottom: 4),
              child: TextButton.icon(
                onPressed: _busy ? null : () => _track(flight),
                icon: const Icon(Icons.my_location),
                label: const Text('Canlı takip et'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    final needsLogin = error?.statusCode == 401;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Uçuşlarım'),
        actions: [
          IconButton(
            tooltip: 'Listeyi yenile',
            onPressed: _busy || needsLogin ? null : _load,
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
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Semantics(liveRegion: true, child: Text(error.message)),
                        if (needsLogin)
                          FilledButton(
                            onPressed: widget.onSignIn ?? _signIn,
                            child: const Text('Giriş yap'),
                          ),
                      ],
                    ),
                  ),
                if (!_busy && error == null && _flights.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Listen boş. Arama sonuçlarındaki sefer detayından uçuş ekleyebilirsin.',
                    ),
                  ),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _flights.length,
                    itemBuilder: (_, index) => _flightCard(_flights[index]),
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Form(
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
            FilledButton.tonalIcon(
              onPressed: widget.enabled ? _submit : null,
              icon: const Icon(Icons.add_alert_outlined),
              label: const Text('Alarm kur'),
            ),
          ],
        ),
      ),
    );
  }
}
