import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:ucus_takip_mobile/screens/aircraft_map_screen.dart';
import 'package:ucus_takip_mobile/services/aircraft_api_client.dart';

Map<String, Object?> aircraft({
  String hex = '4ba001',
  double longitude = 28.74,
  int? altitude,
  bool onGround = false,
  double? heading,
}) => {
  'hex': hex,
  'callsign': heading == null ? null : 'THY101',
  'registration': null,
  'type': null,
  'latitude': 41.26,
  'longitude': longitude,
  'altitudeFeet': altitude,
  'groundSpeedKnots': null,
  'headingDegrees': heading,
  'onGround': onGround,
};

http.Response snapshot([List<Map<String, Object?>> planes = const []]) =>
    http.Response(
      jsonEncode({
        'count': planes.length,
        'fetchedAt': '2026-12-01T10:20:30Z',
        'aircraft': planes,
      }),
      200,
    );

class _TestTiles extends TileProvider {
  final _image = MemoryImage(MockClient.pngResponse().bodyBytes);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _image;
}

void main() {
  test(
    'Sends an anonymous nearby request and parses nullable fields',
    () async {
      final api = AircraftApiClient(
        baseUrl: 'https://example.test',
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(
            request.url.toString(),
            'https://example.test/api/aircraft/nearby?lat=41.2600&lon=28.7400&dist=50',
          );
          expect(request.headers, isNot(contains('Authorization')));
          return snapshot([aircraft(), aircraft(altitude: 0, onGround: true)]);
        }),
      );
      addTearDown(api.close);

      final result = await api.nearby(
        latitude: 41.26,
        longitude: 28.74,
        radiusNm: 50,
      );
      expect(result.count, 2);
      expect(result.fetchedAt, DateTime.utc(2026, 12, 1, 10, 20, 30));
      final unknown = result.aircraft.first;
      expect(unknown.label, '4BA001');
      expect(unknown.callsign, isNull);
      expect(unknown.registration, isNull);
      expect(unknown.type, isNull);
      expect(unknown.altitudeFeet, isNull);
      expect(unknown.groundSpeedKnots, isNull);
      expect(unknown.headingDegrees, isNull);
      expect(result.aircraft.last.altitudeFeet, 0);
      expect(result.aircraft.last.onGround, isTrue);
    },
  );

  test('Surfaces the HTTP 400 error message from the API', () async {
    final api = AircraftApiClient(
      client: MockClient(
        (_) async => http.Response.bytes(
          utf8.encode('{"error":"Geçersiz enlem."}'),
          400,
        ),
      ),
    );
    addTearDown(api.close);

    await expectLater(
      api.nearby(latitude: 91, longitude: 28.74, radiusNm: 50),
      throwsA(
        isA<AircraftApiException>().having(
          (error) => error.message,
          'message',
          'Geçersiz enlem.',
        ),
      ),
    );
  });

  testWidgets('Rotates and colors planes, and opens aircraft details', (
    tester,
  ) async {
    final api = AircraftApiClient(
      client: MockClient(
        (_) async => snapshot([
          aircraft(altitude: 4999, heading: 90),
          aircraft(hex: '4ba002', longitude: 28.3, altitude: 5000),
          aircraft(hex: '4ba003', longitude: 28.1, altitude: 20000),
          aircraft(hex: '4ba004', longitude: 29, altitude: 0, onGround: true),
        ]),
      ),
    );
    addTearDown(api.close);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: AircraftMapScreen(api: api, tileProvider: _TestTiles()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('4 uçak'), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
    for (final label in ['Alçak', 'Orta', 'Yüksek', 'Yerde']) {
      expect(find.text(label), findsOneWidget);
    }

    IconButton marker(String hex) =>
        tester.widget<IconButton>(find.byKey(ValueKey(hex)));
    expect(
      marker('4ba001').style!.foregroundColor!.resolve({}),
      const Color(0xFFE8590C),
    );
    expect(
      marker('4ba002').style!.foregroundColor!.resolve({}),
      const Color(0xFF0D6EFD),
    );
    expect(
      marker('4ba003').style!.foregroundColor!.resolve({}),
      const Color(0xFF7048E8),
    );
    expect(
      marker('4ba004').style!.foregroundColor!.resolve({}),
      const Color(0xFF8A8F98),
    );
    final rotation = (marker('4ba001').icon as Transform).transform;
    expect(rotation.entry(0, 0), closeTo(0, 0.001));
    expect(rotation.entry(1, 0), closeTo(1, 0.001));

    await tester.tap(find.byKey(const ValueKey('4ba001')));
    await tester.pumpAndSettle();
    expect(find.text('THY101'), findsOneWidget);
    expect(find.text('4999 ft'), findsOneWidget);
    expect(find.text('90°'), findsOneWidget);
    expect(find.text('—'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Refreshes after 15 s and preserves the map and planes on 502', (
    tester,
  ) async {
    var calls = 0;
    final api = AircraftApiClient(
      client: MockClient((_) async {
        calls++;
        if (calls == 1) return snapshot([aircraft()]);
        if (calls == 2) {
          return http.Response.bytes(
            utf8.encode('{"error":"Uçak verisi servisine ulaşılamıyor."}'),
            502,
          );
        }
        return snapshot();
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: AircraftMapScreen(api: api, tileProvider: _TestTiles()),
      ),
    );
    await tester.pump();
    final map = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    final initialCenter = map.camera.center;
    final plane = find.byKey(const ValueKey('4ba001'));
    expect(plane, findsOneWidget);

    await tester.pump(const Duration(milliseconds: 14999));
    expect(calls, 1);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(calls, 2);
    expect(
      find.textContaining('Son alınan veriler gösteriliyor.'),
      findsOneWidget,
    );
    expect(find.textContaining('1 uçak'), findsOneWidget);
    expect(plane, findsOneWidget);
    expect(map.camera.center, initialCenter);

    await tester.pump(const Duration(seconds: 15));
    await tester.pump();
    expect(calls, 3);
    expect(
      find.textContaining('Son alınan veriler gösteriliyor.'),
      findsNothing,
    );
    expect(find.textContaining('0 uçak'), findsOneWidget);
    expect(plane, findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 15));
    expect(calls, 3);
  });

  testWidgets('Waits 600 ms after the last move and ignores stale data', (
    tester,
  ) async {
    final initialResponse = Completer<http.Response>();
    final requests = <Uri>[];
    final api = AircraftApiClient(
      client: MockClient((request) async {
        requests.add(request.url);
        if (requests.length == 1) return initialResponse.future;
        return snapshot();
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: AircraftMapScreen(api: api, tileProvider: _TestTiles()),
      ),
    );
    await tester.pump();
    final map = tester
        .widget<FlutterMap>(find.byType(FlutterMap))
        .mapController!;
    map.move(const LatLng(40, 28), 8);
    await tester.pump(const Duration(milliseconds: 300));
    map.move(const LatLng(39, 29), 9);
    await tester.pump(const Duration(milliseconds: 599));
    expect(requests, hasLength(1));
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(requests, hasLength(2));
    expect(requests.last.queryParameters['lat'], '39.0000');
    expect(requests.last.queryParameters['lon'], '29.0000');
    final radius = int.parse(requests.last.queryParameters['dist']!);
    expect(radius, inInclusiveRange(1, 250));
    expect(find.textContaining('0 uçak'), findsOneWidget);

    initialResponse.complete(snapshot([aircraft()]));
    await tester.pump();
    expect(find.textContaining('0 uçak'), findsOneWidget);
    expect(find.textContaining('1 uçak'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
