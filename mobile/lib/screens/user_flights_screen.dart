import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../models/flight_search_response.dart';
import '../models/user_flight.dart';
import '../services/aircraft_api_client.dart';
import '../services/user_flights_api_client.dart';
import 'account_screen.dart';
import 'aircraft_map_screen.dart';

class UserFlightsScreen extends StatefulWidget {
  const UserFlightsScreen({
    super.key,
    this.api,
    this.aircraftApi,
    this.tileProvider,
    this.onSignIn,
  });

  final UserFlightsApiClient? api;
  final AircraftApiClient? aircraftApi;
  final TileProvider? tileProvider;
  final VoidCallback? onSignIn;

  @override
  State<UserFlightsScreen> createState() => _UserFlightsScreenState();
}

class _UserFlightsScreenState extends State<UserFlightsScreen> {
  late final _api = widget.api ?? UserFlightsApiClient();
  List<UserFlight> _flights = [];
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
      if (!mounted) return;
      setState(() {
        _error = error;
        if (error.statusCode == 401) _flights = [];
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
    final flights = await _api.list();
    if (mounted) setState(() => _flights = flights);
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
    return Card.outlined(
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
