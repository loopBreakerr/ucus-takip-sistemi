import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/nearby_aircraft.dart';

class AircraftApiException implements Exception {
  const AircraftApiException(
    this.message, {
    this.statusCode,
    this.searchedCallsign,
  });

  final String message;
  final int? statusCode;
  final String? searchedCallsign;
}

class AircraftApiClient {
  AircraftApiClient({http.Client? client, this.baseUrl = apiBaseUrl})
    : _client = client ?? http.Client();

  final http.Client _client;
  final String baseUrl;
  Timer? _rateLimitTimer;
  AircraftApiException? _rateLimitError;

  AircraftApiException? get rateLimitError => _rateLimitError;

  Future<NearbyAircraftResponse> nearby({
    required double latitude,
    required double longitude,
    required int radiusNm,
    Future<void>? abortTrigger,
  }) => _get(
    'nearby',
    NearbyAircraftResponse.fromJson,
    query: {
      'lat': latitude.toStringAsFixed(4),
      'lon': longitude.toStringAsFixed(4),
      'dist': radiusNm.toString(),
    },
    abortTrigger: abortTrigger,
  );

  Future<({NearbyAircraft aircraft, String searchedCallsign})> byFlight(
    String flightNumber, {
    Future<void>? abortTrigger,
  }) => _get(
    'by-flight',
    (data) => (
      aircraft: NearbyAircraft.fromJson(
        data['aircraft'] as Map<String, dynamic>,
      ),
      searchedCallsign: data['searchedCallsign'] as String,
    ),
    query: {'flightNumber': flightNumber},
    abortTrigger: abortTrigger,
  );

  Future<NearbyAircraft> byCallsign(
    String callsign, {
    Future<void>? abortTrigger,
  }) => _get(
    'callsign/${Uri.encodeComponent(callsign)}',
    (data) => NearbyAircraft.fromJson(data['aircraft'] as Map<String, dynamic>),
    abortTrigger: abortTrigger,
  );

  Future<T> _get<T>(
    String path,
    T Function(Map<String, dynamic>) parse, {
    Map<String, String>? query,
    Future<void>? abortTrigger,
  }) async {
    if (_rateLimitError case final error?) throw error;
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final uri = Uri.parse(base)
        .resolve('api/aircraft/$path')
        .replace(queryParameters: query);
    final deadline = Completer<void>();
    final request = http.AbortableRequest(
      'GET',
      uri,
      abortTrigger: abortTrigger == null
          ? deadline.future
          : Future.any([abortTrigger, deadline.future]),
    )..headers['Accept'] = 'application/json';

    try {
      // ADSB.lol için sunucu zaman aşımı 10 saniye; 502'nin ulaşmasına izin ver.
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(
            const Duration(seconds: 12),
            onTimeout: () {
              deadline.complete();
              throw const AircraftApiException(
                'Uçak verisi servisi zamanında yanıt vermedi.',
              );
            },
          );
      if (response.statusCode != 200) {
        final error = _responseError(response);
        if (response.statusCode == 429) _pauseRequests(response, error);
        throw error;
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return parse(data as Map<String, dynamic>);
    } on http.ClientException {
      throw const AircraftApiException('Uçak verisi servisine bağlanılamadı.');
    } on FormatException {
      throw const AircraftApiException('Uçak verisi yanıtı okunamadı.');
    } on TypeError {
      throw const AircraftApiException('Uçak verisi yanıtı okunamadı.');
    }
  }

  AircraftApiException _responseError(http.Response response) {
    String? message;
    String? searchedCallsign;
    try {
      if (jsonDecode(utf8.decode(response.bodyBytes))
          case final Map<String, dynamic> body) {
        if (body['error'] case final String error) message = error;
        if (body['searchedCallsign'] case final String code) {
          searchedCallsign = code;
        }
      }
    } on FormatException {
      // Proxy yanıtı JSON içermeyebilir.
    }
    return AircraftApiException(
      message ?? 'Uçak verisi alınamadı (HTTP ${response.statusCode}).',
      statusCode: response.statusCode,
      searchedCallsign: searchedCallsign,
    );
  }

  void _pauseRequests(http.Response response, AircraftApiException error) {
    final retryAfter = response.headers.entries
        .where((entry) => entry.key.toLowerCase() == 'retry-after')
        .firstOrNull;
    final retrySeconds = int.tryParse(retryAfter?.value ?? '') ?? 0;
    const minimumWait = Duration(minutes: 3);
    final wait = Duration(seconds: retrySeconds);
    _rateLimitError = error;
    _rateLimitTimer?.cancel();
    _rateLimitTimer = Timer(wait > minimumWait ? wait : minimumWait, () {
      _rateLimitError = null;
    });
  }

  void close() {
    _rateLimitTimer?.cancel();
    _client.close();
  }
}
