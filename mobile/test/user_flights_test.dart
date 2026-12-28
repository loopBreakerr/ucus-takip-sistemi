import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ucus_takip_mobile/models/flight_search_response.dart';
import 'package:ucus_takip_mobile/models/price_alert.dart';
import 'package:ucus_takip_mobile/screens/flight_details_screen.dart';
import 'package:ucus_takip_mobile/screens/user_flights_screen.dart';
import 'package:ucus_takip_mobile/services/aircraft_api_client.dart';
import 'package:ucus_takip_mobile/services/alerts_api_client.dart';
import 'package:ucus_takip_mobile/services/user_flights_api_client.dart';

import 'aircraft_map_test.dart' show TestTiles, aircraft;

void main() {
  testWidgets('Saves airport-local times and shows the duplicate error', (
    tester,
  ) async {
    var requests = 0;
    final api = UserFlightsApiClient(
      readToken: () async => 'session',
      client: MockClient((request) async {
        expect(request.method, 'POST');
        expect(request.url.path, '/api/userflights');
        expect(request.headers['authorization'], 'Bearer session');
        expect(jsonDecode(request.body), {
          'flightNumber': 'TK 1865',
          'airline': 'Türk Hava Yolları',
          'from': 'IST',
          'to': 'FCO',
          'departureTime': '2026-12-05T23:30:00',
          'arrivalTime': '2026-12-06T01:00:00',
          'price': 100.5,
          'currency': 'EUR',
        });
        return ++requests == 1
            ? http.Response('{}', 201)
            : http.Response.bytes(
                utf8.encode('{"error":"Sefer zaten listende."}'),
                409,
              );
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: FlightDetailsScreen(
          flight: FlightOffer(
            flightNumber: 'TK 1865',
            airline: 'Türk Hava Yolları',
            departureTime: DateTime(2026, 12, 5, 23, 30),
            arrivalTime: DateTime(2026, 12, 6, 1),
            durationMinutes: 90,
            price: 100.5,
            currency: 'EUR',
            isSimulated: false,
          ),
          from: 'IST',
          to: 'FCO',
          sourceLabel: null,
          isSimulated: false,
          userFlightsApi: api,
        ),
      ),
    );

    final save = find.text('Seferi kaydet');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
      find.text('Sefer Alarmlarım sekmesindeki takip listene eklendi.'),
      findsOneWidget,
    );
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Sefer zaten listende.'), findsOneWidget);
    expect(requests, 2);
  });

  testWidgets('Saves inline USD targets and preserves flight actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 1024);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final methods = <String>[];
    final aircraftApi = AircraftApiClient(
      client: MockClient((request) async {
        expect(request.url.path, '/api/aircraft/by-flight');
        expect(request.url.queryParameters['flightNumber'], 'TK1865');
        return http.Response(
          jsonEncode({
            'found': true,
            'searchedCallsign': 'THY1865',
            'aircraft': aircraft(altitude: 24000),
          }),
          200,
        );
      }),
    );
    addTearDown(aircraftApi.close);
    final api = UserFlightsApiClient(
      readToken: () async => 'session',
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer session');
        methods.add(request.method);
        if (request.method == 'DELETE') {
          expect(request.url.path, '/api/userflights/41');
          return http.Response('', 204);
        }
        expect(request.url.path, '/api/userflights');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode([
              {
                'id': 41,
                'flightNumber': 'TK1865',
                'airline': 'Türk Hava Yolları',
                'from': 'IST',
                'to': 'FCO',
                'departureTime': '2026-12-05T23:30:00',
                'arrivalTime': '2026-12-06T01:00:00',
                'price': null,
                'currency': null,
              },
              {
                'id': 12,
                'flightNumber': 'LH123',
                'airline': 'Lufthansa',
                'from': 'FRA',
                'to': 'IST',
                'departureTime': '2026-12-06T09:00:00',
                'arrivalTime': '2026-12-06T13:00:00',
                'price': 160,
                'currency': 'EUR',
              },
            ]),
          ),
          200,
        );
      }),
    );
    addTearDown(api.close);
    Map<String, Object>? alert;
    var alertAttempts = 0;
    final alertsApi = AlertsApiClient(
      readToken: () async => 'session',
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer session');
        switch (request.method) {
          case 'GET':
            expect(request.url.path, '/api/pricealerts');
            return http.Response(jsonEncode([?alert]), 200);
          case 'POST':
            expect(request.url.path, '/api/pricealerts');
            expect(jsonDecode(request.body), {
              'userFlightId': 41,
              'targetPrice': 40.25,
            });
            if (++alertAttempts == 1) {
              return http.Response(
                '{"error":"Alarm servisi gecici olarak mesgul."}',
                503,
              );
            }
            alert = {
              'id': 81,
              'userFlightId': 41,
              'targetPrice': 40.25,
              'isActive': true,
              'isTriggered': false,
            };
            return http.Response(jsonEncode(alert), 201);
          case 'DELETE':
            expect(request.url.path, '/api/pricealerts/81');
            alert = null;
            return http.Response('', 204);
          default:
            fail('Unexpected alert request: ${request.method}');
        }
      }),
    );
    addTearDown(alertsApi.close);
    await tester.pumpWidget(
      MaterialApp(
        home: UserFlightsScreen(
          api: api,
          alertsApi: alertsApi,
          aircraftApi: aircraftApi,
          tileProvider: TestTiles(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final first = find.text('IST → FCO');
    final second = find.text('FRA → IST');
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));

    final track = find.text('Canlı takip et').first;
    await tester.ensureVisible(track);
    await tester.pumpAndSettle();
    await tester.tap(track);
    await tester.pumpAndSettle();
    expect(find.text('TK1865'), findsOneWidget);
    expect(find.byKey(const ValueKey('4ba001')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    final firstCard = find.ancestor(of: first, matching: find.byType(Card));
    final secondCard = find.ancestor(of: second, matching: find.byType(Card));
    final firstTarget = find.descendant(
      of: firstCard,
      matching: find.widgetWithText(TextFormField, 'Hedef fiyat (USD)'),
    );
    final secondTarget = find.descendant(
      of: secondCard,
      matching: find.widgetWithText(TextFormField, 'Hedef fiyat (USD)'),
    );
    final submit = find.descendant(
      of: firstCard,
      matching: find.text('Alarm kur'),
    );
    expect(firstTarget, findsOneWidget);
    expect(secondTarget, findsOneWidget);

    await tester.enterText(firstTarget, '0');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sıfırdan büyük'), findsOneWidget);
    expect(alertAttempts, 0);

    await tester.enterText(firstTarget, '40,25');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Alarm servisi gecici olarak mesgul.'), findsOneWidget);
    String valueOf(Finder field) => tester
        .widget<EditableText>(
          find.descendant(of: field, matching: find.byType(EditableText)),
        )
        .controller
        .text;
    expect(valueOf(firstTarget), '40,25');
    expect(valueOf(secondTarget), isEmpty);

    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('40.25 USD'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Aktif'));
    await tester.pumpAndSettle();
    expect(second, findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Tümü'));
    await tester.pumpAndSettle();
    expect(firstTarget, findsNothing);
    expect(secondTarget, findsOneWidget);
    final removeAlert = find.byTooltip('Alarmı kaldır');
    await tester.ensureVisible(removeAlert);
    await tester.pumpAndSettle();
    await tester.tap(removeAlert);
    await tester.pumpAndSettle();
    expect(find.text('40.25 USD'), findsNothing);
    expect(firstTarget, findsOneWidget);

    final delete = find.byTooltip('TK1865 seferini sil');
    await tester.ensureVisible(delete);
    await tester.pumpAndSettle();
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(methods, ['GET']);

    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sil'));
    await tester.pumpAndSettle();
    expect(methods, ['GET', 'DELETE']);
    expect(first, findsNothing);
    expect(second, findsOneWidget);
  });

  testWidgets('Prompts for sign-in without requesting a guest list', (
    tester,
  ) async {
    final api = UserFlightsApiClient(
      readToken: () async => null,
      client: MockClient((_) async => fail('Guest list must not be requested')),
    );
    addTearDown(api.close);
    await tester.pumpWidget(MaterialApp(home: UserFlightsScreen(api: api)));
    await tester.pumpAndSettle();
    expect(find.text('Giriş yap'), findsOneWidget);
    expect(find.text('Uçuşların için giriş yap.'), findsOneWidget);
  });

  Map<String, Object?> alertJson(int flightId, [Map<String, Object?>? last]) =>
      {
        'id': flightId + 100,
        'userFlightId': flightId,
        'targetPrice': 50,
        'isActive': true,
        'isTriggered': false,
        ...?last,
      };

  test('Parses the last checked price, also when it is missing', () {
    final checkedAt = DateTime.utc(2026, 12, 27, 10, 13).toLocal();
    final when = '${displayDate(checkedAt)} ${displayTime(checkedAt)}';
    PriceAlert parse(Object? price) => PriceAlert.fromJson(
      alertJson(1, {
        'lastPrice': price,
        'lastCurrency': 'USD',
        'lastCheckedAt': '2026-12-27T10:13:00Z',
      }),
    );

    expect(parse(35).lastPrice, 35);
    expect(parse(35).lastPriceText, 'Son fiyat: 35 USD ($when)');
    expect(parse(100.0).lastPriceText, 'Son fiyat: 100 USD ($when)');
    expect(parse(170.5).lastPriceText, 'Son fiyat: 170.5 USD ($when)');

    final explicitNulls = PriceAlert.fromJson(
      alertJson(1, {
        'lastPrice': null,
        'lastCurrency': null,
        'lastCheckedAt': null,
      }),
    );
    for (final alert in [explicitNulls, PriceAlert.fromJson(alertJson(1))]) {
      expect(alert.lastPrice, isNull);
      expect(alert.lastCheckedAt, isNull);
      expect(alert.lastPriceText, 'Henüz kontrol edilmedi');
    }
  });

  testWidgets('Shows the last price next to the alert, or that none exists', (
    tester,
  ) async {
    final api = UserFlightsApiClient(
      readToken: () async => 'session',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode([
            for (final id in [1, 2])
              {
                'id': id,
                'flightNumber': 'TK$id',
                'airline': 'THY',
                'from': 'IST',
                'to': 'FCO',
                'departureTime': '2026-12-05T23:30:00',
                'arrivalTime': '2026-12-06T01:00:00',
                'price': null,
                'currency': null,
              },
          ]),
          200,
        ),
      ),
    );
    final alertsApi = AlertsApiClient(
      readToken: () async => 'session',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode([
            alertJson(1, {
              'lastPrice': 35,
              'lastCurrency': 'USD',
              'lastCheckedAt': '2026-12-27T10:13:00Z',
            }),
            alertJson(2),
          ]),
          200,
        ),
      ),
    );
    addTearDown(api.close);
    addTearDown(alertsApi.close);
    await tester.pumpWidget(
      MaterialApp(
        home: UserFlightsScreen(api: api, alertsApi: alertsApi),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Son fiyat: 35 USD ('), findsOneWidget);
    expect(find.text('Henüz kontrol edilmedi'), findsOneWidget);
  });
}
