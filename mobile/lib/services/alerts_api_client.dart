import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/flight_notification.dart';
import '../models/price_alert.dart';
import 'account_api_client.dart';

class AlertsApiException implements Exception {
  const AlertsApiException(this.message, [this.statusCode]);

  final String message;
  final int? statusCode;
}

class AlertsApiClient {
  AlertsApiClient({
    http.Client? client,
    Future<String?> Function()? readToken,
    String baseUrl = apiBaseUrl,
  }) : _client = client ?? http.Client(),
       _readToken = readToken ?? AccountApiClient.readSessionToken,
       _baseUri = Uri.parse(baseUrl);

  final http.Client _client;
  final Future<String?> Function() _readToken;
  final Uri _baseUri;

  Future<List<PriceAlert>> priceAlerts() => _get(
    'pricealerts',
    (json) => (json as List<dynamic>)
        .map((item) => PriceAlert.fromJson(item as Map<String, dynamic>))
        .toList(),
  );

  Future<PriceAlert> createPriceAlert(int userFlightId, double targetPrice) =>
      _post(
        'pricealerts',
        (json) => PriceAlert.fromJson(json as Map<String, dynamic>),
        body: {'userFlightId': userFlightId, 'targetPrice': targetPrice},
      );

  Future<void> deletePriceAlert(int id) => _delete('pricealerts/$id');

  Future<List<FlightNotification>> notifications() => _get(
    'notifications',
    (json) => (json as List<dynamic>)
        .map(
          (item) => FlightNotification.fromJson(item as Map<String, dynamic>),
        )
        .toList(),
  );

  Future<int> unreadCount() => _get(
    'notifications/unread-count',
    (json) => (json as Map<String, dynamic>)['count'] as int,
  );

  Future<void> readNotification(int id) =>
      _post('notifications/$id/read', (_) {});

  Future<void> readAll() => _post('notifications/read-all', (_) {});

  Future<String> checkAlerts() => _post('admin/alerts/check', (json) {
    final result = json as Map<String, dynamic>;
    return 'Kontrol tamamlandı. ${result['checked'] as int} alarm kontrol edildi, '
        '${result['triggered'] as int} tetiklendi, '
        '${result['failed'] as int} hata oluştu.';
  }, timeout: const Duration(seconds: 60));

  Future<void> setPriceOverride(
    String flightNumber,
    String date,
    double price,
  ) => _post(
    'admin/price-override',
    (_) {},
    body: {'flightNumber': flightNumber, 'date': date, 'price': price},
  );

  Future<void> removePriceOverride(String flightNumber, String date) => _delete(
    'admin/price-override',
    query: {'flightNumber': flightNumber, 'date': date},
  );

  Future<T> _get<T>(String path, T Function(Object?) decode) =>
      _request('GET', path, decode);

  Future<T> _post<T>(
    String path,
    T Function(Object?) decode, {
    Map<String, Object>? body,
    Duration timeout = const Duration(seconds: 10),
  }) => _request('POST', path, decode, body: body, timeout: timeout);

  Future<void> _delete(String path, {Map<String, String>? query}) =>
      _request('DELETE', path, (_) {}, query: query);

  Future<T> _request<T>(
    String method,
    String path,
    T Function(Object?) decode, {
    Map<String, Object>? body,
    Map<String, String>? query,
    Duration timeout = const Duration(seconds: 10),
  }) async {
    try {
      final token = await _readToken();
      if (token == null || token.isEmpty) {
        throw const AlertsApiException('Devam etmek için giriş yap.', 401);
      }
      final request = http.Request(
        method,
        _baseUri.resolve('/api/$path').replace(queryParameters: query),
      )..headers['Authorization'] = 'Bearer $token';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decode(response.bodyBytes.isEmpty ? null : _json(response));
      }
      throw AlertsApiException(_errorMessage(response), response.statusCode);
    } on PlatformException {
      throw const AlertsApiException('Oturum bilgisine erişilemedi.');
    } on MissingPluginException {
      throw const AlertsApiException('Oturum bilgisine erişilemedi.');
    } on TimeoutException {
      throw const AlertsApiException('Sunucu zamanında yanıt vermedi.');
    } on http.ClientException {
      throw const AlertsApiException('Sunucuya bağlanılamadı.');
    } on FormatException {
      throw const AlertsApiException('Sunucu yanıtı okunamadı.');
    } on TypeError {
      throw const AlertsApiException('Sunucu yanıtı okunamadı.');
    }
  }

  Object? _json(http.Response response) =>
      jsonDecode(utf8.decode(response.bodyBytes));

  String _errorMessage(http.Response response) {
    try {
      if (_json(response) case {'error': final String message}) return message;
    } on FormatException {
      // Bazı hata yanıtları JSON içermez.
    }
    return switch (response.statusCode) {
      400 => 'Girilen bilgileri kontrol et.',
      401 => 'Oturum sona erdi. Yeniden giriş yap.',
      403 => 'Bu işlem yalnızca yöneticilere açık.',
      404 => 'Kayıt bulunamadı.',
      409 => 'Bu sefer için zaten aktif bir alarm var.',
      _ => 'İşlem tamamlanamadı. Yeniden dene.',
    };
  }

  void close() => _client.close();
}
