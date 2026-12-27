import 'dart:convert';

import 'package:flutter/services.dart';

class AirportOption {
  const AirportOption(
    this.code,
    this.city,
    this.name, [
    this.municipality = '',
  ]);

  final String code;
  final String city;
  final String name;
  final String municipality;

  static const istanbul = AirportOption(
    'IST',
    'İstanbul',
    'İstanbul Havalimanı',
  );
  static const rome = AirportOption(
    'FCO',
    'Roma',
    'Roma Fiumicino Havalimanı',
    'Rome',
  );

  static const suggestions = [
    istanbul,
    AirportOption('SAW', 'İstanbul', 'Sabiha Gökçen Havalimanı'),
    AirportOption('ESB', 'Ankara', 'Esenboğa Havalimanı'),
    AirportOption('ADB', 'İzmir', 'Adnan Menderes Havalimanı'),
    AirportOption('AYT', 'Antalya', 'Antalya Havalimanı'),
    rome,
  ];

  static List<AirportOption>? _airports;
  static Future<List<AirportOption>>? _catalog;

  static Future<List<AirportOption>> catalog() {
    if (_airports case final airports?) return Future.value(airports);
    return _catalog ??= _load();
  }

  static Future<List<AirportOption>> _load() async {
    final source = await rootBundle.loadString('assets/airport_search.tsv');
    final byCode = <String, AirportOption>{};
    for (final line in const LineSplitter().convert(source)) {
      if (line.isEmpty || line.startsWith('#')) continue;
      final fields = line.split('\t');
      byCode[fields[0]] = AirportOption(
        fields[0],
        fields[1],
        fields[2],
        fields.length > 3 ? fields[3] : '',
      );
    }
    for (final airport in suggestions) {
      final original = byCode[airport.code];
      byCode[airport.code] = AirportOption(
        airport.code,
        airport.city,
        airport.name,
        [airport.municipality, if (original != null) original.name].join(' '),
      );
    }
    return _airports = byCode.values.toList(growable: false);
  }
}

const _accented = 'çğıöşüáàâãäåæéèêëíìîïñóòôõøúùûýÿžščřł';
const _plain = 'cgiosuaaaaaaaeeeeiiiinooooouuuyyzscrl';
final _accentMap = Map.fromIterables(_accented.split(''), _plain.split(''));
final _accentPattern = RegExp('[$_accented\u0307]');

String _normalize(String input) => input
    .replaceAll('İ', 'i')
    .toLowerCase()
    .replaceAllMapped(_accentPattern, (match) => _accentMap[match[0]] ?? '');

List<AirportOption> matchAirports(List<AirportOption> catalog, String query) {
  final term = _normalize(query.trim());
  if (term.isEmpty) return AirportOption.suggestions;

  final cityMatches = <AirportOption>[];
  final otherMatches = <AirportOption>[];
  for (final airport in catalog) {
    final code = airport.code.toLowerCase();
    if (code == term) {
      cityMatches.insert(0, airport);
    } else if (_normalize(airport.city).startsWith(term)) {
      cityMatches.add(airport);
    } else if (code.startsWith(term) ||
        _normalize('${airport.city} ${airport.name} ${airport.municipality}')
            .contains(term)) {
      otherMatches.add(airport);
    }
  }
  final matches = [...cityMatches, ...otherMatches].take(12).toList();
  // The flight API also accepts an IATA code for an airport outside the catalog.
  if (matches.isEmpty && RegExp(r'^[a-z]{3}$').hasMatch(term)) {
    final code = term.toUpperCase();
    return [AirportOption(code, code, '')];
  }
  return matches;
}
