import 'package:flutter/material.dart';

class FlightSourceBadge extends StatelessWidget {
  const FlightSourceBadge({
    super.key,
    required this.label,
    required this.isSimulated,
  });

  final String label;
  final bool isSimulated;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Chip(
      label: Text(label),
      labelStyle: TextStyle(
        color: isSimulated
            ? const Color(0xFF684000)
            : colors.onPrimaryContainer,
        fontWeight: FontWeight.w600,
      ),
      backgroundColor: isSimulated
          ? const Color(0xFFFFEBD5)
          : colors.primaryContainer,
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }
}
