import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/nearby_aircraft.dart';

class AircraftApiException implements Exception {
  const AircraftApiException(this.message);

  final String message;
}

class AircraftApiClient {
  AircraftApiClient({http.Client? client, this.baseUrl = apiBaseUrl})
    : _client = client ?? http.Client();

  final http.Client _client;
  final String baseUrl;

  Future<NearbyAircraftResponse> nearby({
    required double latitude,
    required double longitude,
    required int radiusNm,
    Future<void>? abortTrigger,
  }) async {
    final base = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final uri = Uri.parse(base)
        .resolve('api/aircraft/nearby')
        .replace(
          queryParameters: {
            'lat': latitude.toStringAsFixed(4),
            'lon': longitude.toStringAsFixed(4),
            'dist': radiusNm.toString(),
          },
        );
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
      if (response.statusCode == 400 || response.statusCode == 502) {
        final body = jsonDecode(utf8.decode(response.bodyBytes));
        if (body is Map<String, dynamic> && body['error'] is String) {
          throw AircraftApiException(body['error'] as String);
        }
      }
      if (response.statusCode != 200) {
        throw AircraftApiException(
          'Uçak verisi alınamadı (HTTP ${response.statusCode}).',
        );
      }
      final data = jsonDecode(utf8.decode(response.bodyBytes));
      return NearbyAircraftResponse.fromJson(data as Map<String, dynamic>);
    } on http.ClientException {
      throw const AircraftApiException('Uçak verisi servisine bağlanılamadı.');
    } on FormatException {
      throw const AircraftApiException('Uçak verisi yanıtı okunamadı.');
    } on TypeError {
      throw const AircraftApiException('Uçak verisi yanıtı okunamadı.');
    }
  }

  void close() => _client.close();
}
