import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:ucus_takip_mobile/models/airport_coordinates.dart';
import 'package:ucus_takip_mobile/screens/home_screen.dart';
import 'package:ucus_takip_mobile/services/aircraft_api_client.dart';
import 'package:ucus_takip_mobile/services/flight_api_client.dart';
import 'package:ucus_takip_mobile/services/user_flights_api_client.dart';

import 'flight_api_client_test.dart' show searchFixture;

class _TestTiles extends TileProvider {
  final _image = MemoryImage(MockClient.pngResponse().bodyBytes);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    expect(await airportCoordinates('FCO'), const LatLng(41.8045, 12.2520));
  });

  Future<void> openFlights(
    WidgetTester tester,
    FlightApiClient api, {
    List<Uri>? mapRequests,
    UserFlightsApiClient? userFlightsApi,
  }) async {
    final aircraftApi = AircraftApiClient(
      client: MockClient((request) async {
        mapRequests?.add(request.url);
        return http.Response(
          '{"count":0,"fetchedAt":"2026-12-02T12:00:00Z","aircraft":[]}',
          200,
        );
      }),
    );
    addTearDown(aircraftApi.close);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          api: api,
          aircraftApi: aircraftApi,
          userFlightsApi: userFlightsApi,
          tileProvider: _TestTiles(),
        ),
      ),
    );
  }

  Future<void> search(WidgetTester tester) async {
    final button = find.byKey(const Key('searchButton'));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
  }

  testWidgets(
    'Opens flight details and returns to results on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final response = Completer<http.Response>();
      var calls = 0;
      final api = FlightApiClient(
        client: MockClient((_) {
          calls++;
          return response.future;
        }),
      );
      addTearDown(api.close);
      await openFlights(tester, api);
      expect(
        tester.getTopLeft(find.byKey(const Key('toField'))).dy,
        greaterThan(tester.getTopLeft(find.byKey(const Key('fromField'))).dy),
      );
      expect(calls, 0);
      await search(tester);
      expect(find.text('Aranıyor…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('searchButton')))
            .onPressed,
        isNull,
      );
      response.complete(
        http.Response.bytes(utf8.encode(jsonEncode(searchFixture())), 200),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('TK 1983'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Simüle'), findsOneWidget);
      expect(find.text('250.50 USD'), findsOneWidget);
      expect(find.text('02:20 (+1)'), findsOneWidget);

      final detailsButton = find.text('Detayı gör');
      await tester.pumpAndSettle();
      await tester.ensureVisible(detailsButton);
      await tester.pumpAndSettle();
      await tester.tap(detailsButton);
      await tester.pumpAndSettle();
      expect(find.text('Sefer detayı'), findsOneWidget);
      expect(find.text('TK 1983'), findsOneWidget);
      expect(find.text('Türk Hava Yolları'), findsOneWidget);
      expect(find.text('Simüle veri'), findsOneWidget);
      expect(find.text('15.12.2026 · 23:30'), findsOneWidget);
      expect(find.text('16.12.2026 · 02:20'), findsOneWidget);
      expect(find.text('2 sa 50 dk'), findsOneWidget);
      expect(find.text('250.50 USD'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(detailsButton, findsOneWidget);
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Validates same-airport search without calling API', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var calls = 0;
    final api = FlightApiClient(
      client: MockClient((_) async {
        calls++;
        return http.Response(jsonEncode(searchFixture()), 200);
      }),
    );
    addTearDown(api.close);
    await openFlights(tester, api);
    expect(
      tester.getTopLeft(find.byKey(const Key('toField'))).dy,
      tester.getTopLeft(find.byKey(const Key('fromField'))).dy,
    );
    await tester.enterText(find.byKey(const Key('toField')), 'ist');
    await search(tester);
    expect(find.text('Kalkış ve varış farklı olmalı.'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets('Displays API error and retries into an empty result', (
    tester,
  ) async {
    var calls = 0;
    final api = FlightApiClient(
      client: MockClient((_) async {
        calls++;
        return calls == 1
            ? http.Response('{"error":"Rota hatasi"}', 400)
            : http.Response(jsonEncode(searchFixture(empty: true)), 200);
      }),
    );
    addTearDown(api.close);
    await openFlights(tester, api);
    await search(tester);
    await tester.pumpAndSettle();
    expect(find.text('Rota hatasi'), findsOneWidget);
    await tester.ensureVisible(find.text('Tekrar dene'));
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sefer bulunamadı.'), findsOneWidget);
    expect(calls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Shows Istanbul, focuses the departure airport and expands it', (
    tester,
  ) async {
    final mapRequests = <Uri>[];
    final api = FlightApiClient(
      client: MockClient((request) async {
        final query = request.url.queryParameters;
        return http.Response(
          jsonEncode({
            ...searchFixture(empty: true),
            'from': query['from'],
            'to': query['to'],
          }),
          200,
        );
      }),
    );
    addTearDown(api.close);
    await openFlights(tester, api, mapRequests: mapRequests);
    await tester.pumpAndSettle();
    FlutterMap visibleMap() => tester.widget(find.byType(FlutterMap));
    expect(visibleMap().options.initialCenter, istanbulMapCenter);
    expect(find.text('İstanbul çevresi'), findsOneWidget);
    expect(find.text('Alçak'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('fromField')), 'fco');
    await tester.enterText(find.byKey(const Key('toField')), 'ist');
    await search(tester);
    await tester.pumpAndSettle();
    const rome = LatLng(41.8045, 12.2520);
    expect(visibleMap().options.initialCenter, rome);
    expect(mapRequests.last.queryParameters['lon'], '12.2520');
    expect(find.text('FCO çevresi'), findsOneWidget);

    final expand = find.byKey(const Key('expandAircraftMap'));
    await tester.ensureVisible(expand);
    await tester.tap(expand);
    await tester.pumpAndSettle();
    expect(visibleMap().options.initialCenter, rome);
    final calls = mapRequests.length;
    await tester.pump(const Duration(seconds: 30));
    await tester.pump();
    expect(mapRequests.length, calls + 1);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('fromField')), 'zzz');
    await search(tester);
    await tester.pumpAndSettle();
    expect(visibleMap().options.initialCenter, rome);
    expect(find.text('ZZZ için harita konumu bulunamadı.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Bottom tabs keep the search and pause its map while hidden', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    FlutterSecureStorage.setMockInitialValues({});
    String? token;
    var listCalls = 0;
    final lists = UserFlightsApiClient(
      readToken: () async => token,
      client: MockClient((request) async {
        listCalls++;
        expect(request.headers['authorization'], 'Bearer session');
        return http.Response('[]', 200);
      }),
    );
    final searchApi = FlightApiClient(
      client: MockClient(
        (_) async => http.Response(jsonEncode(searchFixture(empty: true)), 200),
      ),
    );
    addTearDown(lists.close);
    addTearDown(searchApi.close);
    final mapRequests = <Uri>[];
    await openFlights(
      tester,
      searchApi,
      mapRequests: mapRequests,
      userFlightsApi: lists,
    );
    await search(tester);
    await tester.pumpAndSettle();
    final emptyResult = find.textContaining('Sefer bulunamadı.');
    await tester.scrollUntilVisible(
      emptyResult,
      150,
      scrollable: find.byType(Scrollable).first,
    );

    Future<void> openTab(String label) async {
      await tester.tap(find.widgetWithText(NavigationDestination, label));
      await tester.pumpAndSettle();
    }

    await openTab('Uçuşlarım');
    expect(find.text('Uçuşların için giriş yap.'), findsOneWidget);
    expect(listCalls, 0);
    final mapCalls = mapRequests.length;
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      2,
    );
    await tester.pump(const Duration(seconds: 60));
    expect(mapRequests, hasLength(mapCalls));

    token = 'session';
    await openTab('Uçuşlarım');
    expect(find.textContaining('Listen boş.'), findsOneWidget);
    expect(listCalls, 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
    expect(emptyResult.hitTestable(), findsOneWidget);
    expect(mapRequests, hasLength(mapCalls + 1));
  });
}
