import 'package:flutter/material.dart';

import '../models/flight_search_response.dart';

class FlightDetailsScreen extends StatelessWidget {
  const FlightDetailsScreen({
    super.key,
    required this.flight,
    required this.from,
    required this.to,
    required this.sourceLabel,
  });

  final FlightOffer flight;
  final String from;
  final String to;
  final String? sourceLabel;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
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
                Text('$from → $to', style: textTheme.titleLarge),
                const SizedBox(height: 12),
                Text(flight.flightNumber, style: textTheme.headlineMedium),
                Text(flight.airline, style: textTheme.titleMedium),
                if (source != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Chip(label: Text(source)),
                  ),
                const SizedBox(height: 16),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      ListTile(
                        title: const Text('Kalkış'),
                        subtitle: Text(
                          '${displayDate(flight.departureTime)} · ${displayTime(flight.departureTime)}',
                        ),
                      ),
                      ListTile(
                        title: const Text('Varış'),
                        subtitle: Text(
                          '${displayDate(flight.arrivalTime)} · ${displayTime(flight.arrivalTime)}',
                        ),
                      ),
                      ListTile(
                        title: const Text('Süre'),
                        subtitle: Text(flight.displayDuration),
                      ),
                      ListTile(
                        title: const Text('Teklif fiyatı'),
                        subtitle: Text(flight.displayPrice),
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
