import 'package:flutter/material.dart';

import '../models/flight_search_response.dart';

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
    final primary = Theme.of(context).colorScheme.primary;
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
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFEAEDFF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.flight_rounded, color: primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      flight.flightNumber,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      flight.airline,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF596474),
                      ),
                    ),
                  ],
                ),
              ),
              if (flight.isSimulated)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFDDB8),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Text(
                    'Simüle',
                    style: TextStyle(fontSize: 11, color: Color(0xFF684000)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _airport(from, displayTime(flight.departureTime), false),
              ),
              Expanded(
                child: Column(
                  children: [
                    Icon(Icons.east_rounded, color: primary),
                    const SizedBox(height: 6),
                    Text(
                      flight.displayDuration,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF596474),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _airport(
                  to,
                  '${displayTime(flight.arrivalTime)}${dayOffset > 0 ? ' (+$dayOffset)' : ''}',
                  true,
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: Color(0xFFEAEDFF)),
          ),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Teklif fiyatı',
                    style: TextStyle(fontSize: 13, color: Color(0xFF596474)),
                  ),
                  Text(
                    flight.displayPrice,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: primary,
                    ),
                  ),
                ],
              ),
              TextButton.icon(
                onPressed: onDetails,
                icon: const Icon(Icons.arrow_forward_rounded),
                iconAlignment: IconAlignment.end,
                label: const Text('Detayı gör'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _airport(String code, String time, bool alignEnd) => Column(
    crossAxisAlignment: alignEnd
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start,
    children: [
      Text(
        code,
        style: const TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w800,
          color: Color(0xFF131B2E),
        ),
      ),
      const SizedBox(height: 6),
      Text(
        time,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
    ],
  );
}
