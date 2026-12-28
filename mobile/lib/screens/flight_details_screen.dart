import 'package:flutter/material.dart';

import '../models/flight_search_response.dart';
import '../services/user_flights_api_client.dart';
import '../widgets/flight_source_badge.dart';
import 'account_screen.dart';

class FlightDetailsScreen extends StatefulWidget {
  const FlightDetailsScreen({
    super.key,
    required this.flight,
    required this.from,
    required this.to,
    required this.sourceLabel,
    required this.isSimulated,
    this.userFlightsApi,
  });

  final FlightOffer flight;
  final String from;
  final String to;
  final String? sourceLabel;
  final bool isSimulated;
  final UserFlightsApiClient? userFlightsApi;

  @override
  State<FlightDetailsScreen> createState() => _FlightDetailsScreenState();
}

class _FlightDetailsScreenState extends State<FlightDetailsScreen> {
  late final _userFlightsApi = widget.userFlightsApi ?? UserFlightsApiClient();
  bool _saving = false;

  @override
  void dispose() {
    if (widget.userFlightsApi == null) _userFlightsApi.close();
    super.dispose();
  }

  Future<void> _addToList() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      try {
        await _saveFlight();
      } on UserFlightsApiException catch (error) {
        if (error.statusCode != 401) rethrow;
        if (!mounted) return;
        final signedIn = await AccountScreen.signIn(context);
        if (signedIn != true || !mounted) return;
        await _saveFlight();
      }
      _showMessage('Sefer Alarmlarım sekmesindeki takip listene eklendi.');
    } on UserFlightsApiException catch (error) {
      _showMessage(error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveFlight() => _userFlightsApi.add(
    flight: widget.flight,
    from: widget.from,
    to: widget.to,
  );

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final source = widget.sourceLabel;
    final flight = widget.flight;

    return Scaffold(
      appBar: AppBar(title: const Text('Sefer detayı')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  flight.flightNumber,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(flight.airline, style: theme.textTheme.titleMedium),
                if (source != null) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FlightSourceBadge(
                      label: source,
                      isSimulated: widget.isSimulated,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  color: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: const BorderSide(color: Color(0xFFEAEDFF)),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(
                          Icons.flight_takeoff_rounded,
                          color: colors.primary,
                        ),
                        title: Text('Kalkış · ${widget.from}'),
                        subtitle: Text(
                          '${displayDate(flight.departureTime)} · ${displayTime(flight.departureTime)}',
                        ),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      ListTile(
                        leading: Icon(
                          Icons.flight_land_rounded,
                          color: colors.primary,
                        ),
                        title: Text('Varış · ${widget.to}'),
                        subtitle: Text(
                          '${displayDate(flight.arrivalTime)} · ${displayTime(flight.arrivalTime)}',
                        ),
                      ),
                      const Divider(height: 1, indent: 16, endIndent: 16),
                      ListTile(
                        leading: Icon(
                          Icons.schedule_rounded,
                          color: colors.primary,
                        ),
                        title: const Text('Uçuş süresi'),
                        subtitle: Text(flight.displayDuration),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _saving ? null : _addToList,
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: Text(_saving ? 'Ekleniyor…' : 'Seferi kaydet'),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Teklif fiyatı',
                        style: TextStyle(color: colors.onPrimaryContainer),
                      ),
                      Text(
                        flight.displayPrice,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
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
