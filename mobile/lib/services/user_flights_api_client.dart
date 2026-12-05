import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/flight_search_response.dart';
import '../models/user_flight.dart';
import 'account_api_client.dart';

class UserFlightsApiException implements Exception {
  const UserFlightsApiException(this.message, [this.statusCode]);

  final String message;
  final int? statusCode;
}

class UserFlightsApiClient {
  UserFlightsApiClient({
    http.Client? client,
    Future<String?> Function()? readToken,
    String baseUrl = apiBaseUrl,
  }) : _client = client ?? http.Client(),
       _readToken = readToken ?? AccountApiClient.readSessionToken,
       _uri = Uri.parse(baseUrl).resolve('/api/userflights');

  final http.Client _client;
  final Future<String?> Function() _readToken;
  final Uri _uri;

  Future<List<UserFlight>> list() async {
    final response = await _request('GET', _uri, 200);
    try {
      final items =
          jsonDecode(utf8.decode(response.bodyBytes)) as List<dynamic>;
      return items
          .map((item) => UserFlight.fromJson(item as Map<String, dynamic>))
          .toList(growable: false);
    } on FormatException {
      throw const UserFlightsApiException('Uçuş listesi yanıtı okunamadı.');
    } on TypeError {
      throw const UserFlightsApiException('Uçuş listesi yanıtı okunamadı.');
    }
  }

  Future<void> add({
    required FlightOffer flight,
    required String from,
    required String to,
  }) async {
    // API, saatleri ilgili havaalanının yerel saati olarak saklar.
    String localTime(DateTime time) =>
        '${apiDate(time)}T${displayTime(time)}:${time.second.toString().padLeft(2, '0')}';

    await _request(
      'POST',
      _uri,
      201,
      body: {
        'flightNumber': flight.flightNumber,
        'airline': flight.airline,
        'from': from,
        'to': to,
        'departureTime': localTime(flight.departureTime),
        'arrivalTime': localTime(flight.arrivalTime),
        'price': flight.price,
        'currency': flight.currency,
      },
    );
  }

  Future<void> delete(int id) async {
    await _request('DELETE', _uri.replace(path: '${_uri.path}/$id'), 204);
  }

  Future<http.Response> _request(
    String method,
    Uri uri,
    int expectedStatus, {
    Map<String, Object>? body,
  }) async {
    try {
      final token = await _readToken();
      if (token == null || token.isEmpty) {
        throw const UserFlightsApiException('Uçuşların için giriş yap.', 401);
      }
      final request = http.Request(method, uri)
        ..headers['Authorization'] = 'Bearer $token';
      if (body != null) {
        request.headers['Content-Type'] = 'application/json';
        request.body = jsonEncode(body);
      }
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == expectedStatus) return response;
      throw UserFlightsApiException(
        _errorMessage(response),
        response.statusCode,
      );
    } on PlatformException {
      throw const UserFlightsApiException('Oturum bilgisine erişilemedi.');
    } on TimeoutException {
      throw const UserFlightsApiException(
        'Uçuş listesi zamanında yanıt vermedi.',
      );
    } on http.ClientException {
      throw const UserFlightsApiException('Uçuş listesine bağlanılamadı.');
    }
  }

  String _errorMessage(http.Response response) {
    try {
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body case {'error': final String message}) return message;
    } on FormatException {
      // Bazı hata yanıtları JSON içermeyebilir.
    }
    return switch (response.statusCode) {
      401 => 'Oturum sona erdi. Yeniden giriş yap.',
      404 => 'Uçuş listede bulunamadı.',
      409 => 'Bu sefer aynı gün için zaten listende.',
      _ => 'Uçuş listesi işlemi tamamlanamadı.',
    };
  }

  void close() => _client.close();
}
