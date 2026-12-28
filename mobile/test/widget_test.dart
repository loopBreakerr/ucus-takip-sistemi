import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:ucus_takip_mobile/models/airport_coordinates.dart';
import 'package:ucus_takip_mobile/models/airport_option.dart';
import 'package:ucus_takip_mobile/models/flight_search_response.dart'
    show displayDate;
import 'package:ucus_takip_mobile/screens/home_screen.dart';
import 'package:ucus_takip_mobile/services/aircraft_api_client.dart';
import 'package:ucus_takip_mobile/services/alerts_api_client.dart';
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
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  Future<void> openTab(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(NavigationDestination, label));
    await tester.pumpAndSettle();
  }

  Future<void> openFlights(
    WidgetTester tester,
    FlightApiClient api, {
    List<Uri>? mapRequests,
    UserFlightsApiClient? userFlightsApi,
    bool openBooking = true,
    List<Map<String, Object?>> radarAircraft = const [],
    List<Map<String, Object?>> priceAlerts = const [],
  }) async {
    final alertsApi = AlertsApiClient(
      client: MockClient(
        (request) async => http.Response(
          request.url.path == '/api/pricealerts'
              ? jsonEncode(priceAlerts)
              : '{"count":0}',
          200,
        ),
      ),
    );
    addTearDown(alertsApi.close);
    final aircraftApi = AircraftApiClient(
      client: MockClient((request) async {
        mapRequests?.add(request.url);
        return http.Response(
          jsonEncode({
            'count': radarAircraft.length,
            'fetchedAt': '2026-12-02T12:00:00Z',
            'aircraft': radarAircraft,
          }),
          200,
        );
      }),
    );
    addTearDown(aircraftApi.close);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('tr'),
        supportedLocales: const [Locale('tr')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: HomeScreen(
          api: api,
          aircraftApi: aircraftApi,
          alertsApi: alertsApi,
          userFlightsApi: userFlightsApi,
          tileProvider: _TestTiles(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (openBooking) await openTab(tester, 'Bilet Ara');
  }

  Future<void> search(WidgetTester tester) async {
    final button = find.byKey(const Key('searchButton'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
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

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(detailsButton, findsOneWidget);
      expect(calls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Updates the selected date on the separate booking tab', (
    tester,
  ) async {
    final api = FlightApiClient(
      client: MockClient((_) async => throw StateError('Unexpected search')),
    );
    addTearDown(api.close);
    await openFlights(tester, api);
    await tester.pumpAndSettle();

    final from = find.byKey(const Key('fromField'));
    final to = find.byKey(const Key('toField'));
    expect(find.byType(FlutterMap), findsNothing);
    await tester.tap(find.byTooltip('Kalkış ve varışı değiştir'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(from).controller!.text, 'Roma');
    expect(tester.widget<TextField>(to).controller!.text, 'İstanbul');

    final dateButton = find.byKey(const Key('dateField'));
    await tester.ensureVisible(dateButton);
    await tester.pumpAndSettle();
    await tester.tap(dateButton);
    await tester.pumpAndSettle();
    final picker = find.byType(DatePickerDialog);
    expect(picker, findsOneWidget);
    final initialDate = tester.widget<DatePickerDialog>(picker).initialDate!;
    expect(find.text('Uçuş tarihini seç'), findsOneWidget);
    await tester.tap(find.text('Vazgeç'));
    await tester.pumpAndSettle();
    expect(find.text(displayDate(initialDate)), findsOneWidget);

    await tester.tap(dateButton);
    await tester.pumpAndSettle();
    final today = DateUtils.dateOnly(DateTime.now());
    if (today.month != initialDate.month) {
      final context = tester.element(picker);
      final previousMonth = MaterialLocalizations.of(context)
          .previousMonthTooltip;
      await tester.tap(find.byTooltip(previousMonth));
      await tester.pumpAndSettle();
    }
    await tester.tap(
      find.descendant(of: picker, matching: find.text('${today.day}')),
    );
    await tester.tap(find.text('Seç'));
    await tester.pumpAndSettle();
    expect(picker, findsNothing);
    expect(find.text(displayDate(today)), findsOneWidget);
  });

  testWidgets(
    'Shows active price alerts before booking and opens saved flights',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({'account_session': 'session'});
      final api = FlightApiClient(
        client: MockClient(
          (_) async => throw StateError('Unexpected ticket search'),
        ),
      );
      final lists = UserFlightsApiClient(
        client: MockClient((_) async => http.Response('[]', 200)),
      );
      addTearDown(api.close);
      addTearDown(lists.close);

      await openFlights(
        tester,
        api,
        userFlightsApi: lists,
        priceAlerts: [
          {
            'id': 1,
            'userFlightId': 10,
            'targetPrice': 145,
            'isActive': true,
            'isTriggered': false,
            'flightNumber': 'TK 1861',
            'from': 'IST',
            'to': 'FCO',
            'currency': 'USD',
          },
          {
            'id': 2,
            'userFlightId': 11,
            'targetPrice': 100,
            'isActive': false,
            'isTriggered': true,
          },
        ],
      );
      expect(find.text('1 aktif alarm'), findsOneWidget);
      expect(find.text('TK 1861 · IST → FCO'), findsOneWidget);
      expect(find.text('Hedef · 145.00 USD'), findsOneWidget);

      final manage = find.text('Alarmları yönet');
      await tester.ensureVisible(manage);
      await tester.pumpAndSettle();
      await tester.tap(manage);
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
    },
  );

  testWidgets('Validates same-airport search without calling API', (
    tester,
  ) async {
    await tester.runAsync(AirportOption.catalog);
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
    final to = find.byKey(const Key('toField'));
    await tester.tap(to);
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Sabiha Gökçen Havalimanı'), findsNothing);

    await tester.enterText(to, 'istanbul');
    await tester.pumpAndSettle();
    expect(find.text('Sabiha Gökçen Havalimanı'), findsOneWidget);
    await tester.tap(find.text('İstanbul Havalimanı'));
    await tester.pumpAndSettle();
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
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tekrar dene'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sefer bulunamadı.'), findsOneWidget);
    expect(calls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Radar expands in place and shows a guest prompt for aircraft', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final mapRequests = <Uri>[];
    final api = FlightApiClient(
      client: MockClient(
        (_) async => throw StateError('Unexpected ticket search'),
      ),
    );
    addTearDown(api.close);
    await openFlights(
      tester,
      api,
      mapRequests: mapRequests,
      openBooking: false,
      radarAircraft: [
        {
          'hex': 'abc123',
          'callsign': 'THY123',
          'latitude': 41.32,
          'longitude': 28.95,
          'onGround': false,
        },
        {
          'hex': 'abc456',
          'callsign': 'THY456',
          'latitude': 41.02,
          'longitude': 28.76,
          'onGround': false,
        },
      ],
    );

    final map = find.byType(FlutterMap);
    final initialHeight = tester.getSize(map).height;
    expect(
      tester.widget<FlutterMap>(map).options.initialCenter,
      istanbulMapCenter,
    );
    expect(find.byKey(const Key('searchButton')), findsNothing);
    expect(find.byKey(const Key('radarSearchField')), findsOneWidget);
    await tester.tap(find.byTooltip('Haritayı genişlet'));
    await tester.pumpAndSettle();
    expect(tester.getSize(map).height, greaterThan(initialHeight));
    expect(
      tester.widget<FlutterMap>(map).mapController!.camera.zoom,
      lessThan(8),
    );
    expect(find.byType(NavigationBar), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(mapRequests.length, greaterThan(1));
    await tester.tap(find.byTooltip('Haritayı küçült'));
    await tester.pumpAndSettle();
    expect(tester.getSize(map).height, initialHeight);

    final otherPlane = find.byKey(const ValueKey('abc456'));
    await tester.tap(otherPlane);
    await tester.pumpAndSettle();
    expect(find.text('THY456'), findsWidgets);
    expect(find.textContaining('takip etmek için giriş'), findsOneWidget);
    await tester.ensureVisible(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Searches the radar and follows an aircraft after sign-in', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({'account_session': 'session'});
    final api = FlightApiClient(
      client: MockClient(
        (_) async => throw StateError('Unexpected ticket search'),
      ),
    );
    addTearDown(api.close);
    final plane = <String, Object?>{
      'hex': 'abc123',
      'callsign': 'THY123',
      'latitude': 41.32,
      'longitude': 28.95,
      'onGround': false,
    };
    await openFlights(tester, api, openBooking: false, radarAircraft: [plane]);

    await tester.enterText(find.byKey(const Key('radarSearchField')), 'thy123');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    final map = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    expect(map.camera.center, const LatLng(41.32, 28.95));
    final follow = find.text('Uçağı takip et');
    await tester.ensureVisible(follow);
    await tester.pumpAndSettle();
    await tester.tap(follow);
    await tester.pumpAndSettle();
    expect(find.text('Takibi durdur'), findsOneWidget);

    plane['longitude'] = 29.12;
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(map.camera.center, const LatLng(41.32, 29.12));

    await tester.tap(find.text('Takibi durdur'));
    await tester.pumpAndSettle();
    plane['longitude'] = 29.25;
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(map.camera.center, const LatLng(41.32, 29.12));
  });

  testWidgets('Bottom tabs keep searches and pause the radar while hidden', (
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

    await openTab(tester, 'Alarmlarım');
    expect(find.text('Uçuşların için giriş yap.'), findsOneWidget);
    expect(listCalls, 0);
    final mapCalls = mapRequests.length;
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();
    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
    await tester.pump(const Duration(seconds: 60));
    expect(mapRequests, hasLength(mapCalls));

    token = 'session';
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await openTab(tester, 'Bilet Ara');
    expect(emptyResult.hitTestable(), findsOneWidget);
    await openTab(tester, 'Alarmlarım');
    expect(find.text('Henüz kayıtlı sefer yok'), findsOneWidget);
    expect(listCalls, 1);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(mapRequests, hasLength(mapCalls + 1));
  });
}
