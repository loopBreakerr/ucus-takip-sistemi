import 'package:flutter/material.dart';

import '../models/flight_search_response.dart';
import '../theme/sky_palette.dart';
import 'flight_source_badge.dart';

class FlightCard extends StatelessWidget {
  const FlightCard({
    super.key,
    required this.flight,
    required this.from,
    required this.to,
    required this.onDetails,
  });

  final FlightOffer flight;
  final String from;
  final String to;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final departureDay = DateTime.utc(
      flight.departureTime.year,
      flight.departureTime.month,
      flight.departureTime.day,
    );
    final arrivalDay = DateTime.utc(
      flight.arrivalTime.year,
      flight.arrivalTime.month,
      flight.arrivalTime.day,
    );
    final dayOffset = arrivalDay.difference(departureDay).inDays;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: SkyPalette.border),
        boxShadow: const [
          BoxShadow(
            color: SkyPalette.shadow,
            blurRadius: 16,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: SkyPalette.tint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.flight_rounded,
                  color: SkyPalette.primary,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      flight.flightNumber,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: SkyPalette.ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      flight.airline,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: SkyPalette.muted,
                      ),
                    ),
                  ],
                ),
              ),
              if (flight.isSimulated)
                const Padding(
                  padding: EdgeInsets.only(left: 6),
                  child: FlightSourceBadge(label: 'Simüle', isSimulated: true),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFF1F8FC), Color(0xFFFFFAED)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: SkyPalette.border),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _AirportTime(
                    code: from,
                    time: displayTime(flight.departureTime),
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      const Row(
                        children: [
                          Expanded(child: Divider(color: SkyPalette.border)),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 5),
                            child: RotatedBox(
                              quarterTurns: 1,
                              child: Icon(
                                Icons.flight_rounded,
                                size: 17,
                                color: SkyPalette.primary,
                              ),
                            ),
                          ),
                          Expanded(child: Divider(color: SkyPalette.border)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        flight.displayDuration,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: SkyPalette.muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _AirportTime(
                    code: to,
                    time:
                        '${displayTime(flight.arrivalTime)}${dayOffset > 0 ? ' (+$dayOffset)' : ''}',
                    arrival: true,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Teklif fiyatı',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: SkyPalette.muted,
                    ),
                  ),
                  Text(
                    flight.displayPrice,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: SkyPalette.ink,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.35,
                    ),
                  ),
                ],
              ),
              FilledButton.tonalIcon(
                onPressed: onDetails,
                style: FilledButton.styleFrom(
                  backgroundColor: SkyPalette.tint,
                  foregroundColor: SkyPalette.primary,
                ),
                icon: const Icon(Icons.arrow_forward_rounded, size: 17),
                iconAlignment: IconAlignment.end,
                label: const Text('Detayı gör'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AirportTime extends StatelessWidget {
  const _AirportTime({
    required this.code,
    required this.time,
    this.arrival = false,
  });

  final String code;
  final String time;
  final bool arrival;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: arrival
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          code,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: SkyPalette.ink,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          time,
          textAlign: arrival ? TextAlign.end : TextAlign.start,
          style: theme.textTheme.labelLarge?.copyWith(
            color: arrival ? const Color(0xFF8A4800) : SkyPalette.primary,
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}
