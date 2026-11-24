import 'package:flutter/material.dart';

import '../models/flight_search_response.dart';
import '../widgets/flight_source_badge.dart';

class FlightDetailsScreen extends StatelessWidget {
  const FlightDetailsScreen({
    super.key,
    required this.flight,
    required this.from,
    required this.to,
    required this.sourceLabel,
    required this.isSimulated,
  });

  final FlightOffer flight;
  final String from;
  final String to;
  final String? sourceLabel;
  final bool isSimulated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final source = sourceLabel;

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
                      isSimulated: isSimulated,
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
                        title: Text('Kalkış · $from'),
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
                        title: Text('Varış · $to'),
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
