import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

const istanbulMapCenter = LatLng(41.26, 28.74);

Future<LatLng?> airportCoordinates(String code) async {
  try {
    final airports = _airports ??= await _loadAirports();
    return airports[code];
  } on FlutterError {
    return null;
  }
}

Map<String, LatLng>? _airports;

Future<Map<String, LatLng>> _loadAirports() async {
  final csv = await rootBundle.loadString('assets/airport_coordinates.csv');
  final airports = <String, LatLng>{};
  for (final line in const LineSplitter().convert(csv)) {
    if (line.isEmpty || line.startsWith('#')) continue;
    final fields = line.split(',');
    airports[fields[0]] = LatLng(
      double.parse(fields[1]),
      double.parse(fields[2]),
    );
  }
  return airports;
}
