import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ucus_takip_mobile/screens/home_screen.dart';
import 'package:ucus_takip_mobile/screens/notifications_screen.dart';
import 'package:ucus_takip_mobile/services/account_api_client.dart';
import 'package:ucus_takip_mobile/services/aircraft_api_client.dart';
import 'package:ucus_takip_mobile/services/alerts_api_client.dart';

class _TestTiles extends TileProvider {
  final _image = MemoryImage(MockClient.pngResponse().bodyBytes);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      _image;
}

void main() {
  testWidgets('Read actions report the updated badge count', (tester) async {
    final readIds = <int>{};
    final counts = <int>[];
    final api = AlertsApiClient(
      readToken: () async => 'session',
      client: MockClient((request) async {
        expect(request.headers['authorization'], 'Bearer session');
        switch ((request.method, request.url.path)) {
          case ('GET', '/api/notifications'):
            return http.Response(
              jsonEncode([
                for (final id in [2, 1])
                  {
                    'id': id,
                    'message': 'Alert $id',
                    'isRead': readIds.contains(id),
                    'createdAt': '2026-12-12T12:00:00Z',
                  },
              ]),
              200,
            );
          case ('POST', '/api/notifications/2/read'):
            readIds.add(2);
            return http.Response('', 204);
          case ('POST', '/api/notifications/read-all'):
            readIds.addAll([1, 2]);
            return http.Response('{"updated":1}', 200);
          default:
            fail('Unexpected notification request: ${request.url}');
        }
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: NotificationsScreen(
          api: api,
          onSignIn: () => fail('The test session is valid'),
          onUnreadCount: counts.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(counts, [2]);
    expect(find.text('Alert 2'), findsOneWidget);

    await tester.tap(find.byTooltip('Okundu say').first);
    await tester.pumpAndSettle();
    expect(counts, [2, 1]);
    expect(find.byTooltip('Okundu say'), findsOneWidget);

    await tester.tap(find.text('Tümünü okundu say'));
    await tester.pumpAndSettle();
    expect(counts, [2, 1, 0]);
    expect(find.byTooltip('Okundu say'), findsNothing);
    expect(find.text('Alert 2'), findsOneWidget);
  });

  final banner = find.text('Yeni bildirim var');
  var unread = 0;
  var listCalls = 0;

  Future<void> openHome(WidgetTester tester) async {
    final aircraftApi = AircraftApiClient(
      client: MockClient(
        (_) async => http.Response(
          '{"count":0,"fetchedAt":"2026-12-02T12:00:00Z","aircraft":[]}',
          200,
        ),
      ),
    );
    final alertsApi = AlertsApiClient(
      readToken: () async => 'session',
      client: MockClient((request) async {
        if (request.url.path == '/api/notifications/unread-count') {
          return http.Response('{"count":$unread}', 200);
        }
        listCalls++;
        return http.Response('[]', 200);
      }),
    );
    addTearDown(aircraftApi.close);
    addTearDown(alertsApi.close);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          aircraftApi: aircraftApi,
          alertsApi: alertsApi,
          tileProvider: _TestTiles(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Rozetin 30 saniyelik yenilemesini bir kez çalıştırır.
  Future<void> poll(WidgetTester tester, int count) async {
    unread = count;
    await tester.pump(const Duration(seconds: 30));
    await tester.pumpAndSettle();
  }

  Future<void> expireBanner(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
  }

  String selectedTab(WidgetTester tester) {
    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    return (bar.destinations[bar.selectedIndex] as NavigationDestination).label;
  }

  setUp(() => listCalls = 0);

  testWidgets('Shows the banner only when the unread count increases', (
    tester,
  ) async {
    unread = 2;
    await openHome(tester);
    expect(banner, findsNothing, reason: 'first load');

    await poll(tester, 2);
    expect(banner, findsNothing, reason: 'same count');

    await poll(tester, 3);
    expect(banner, findsOneWidget);
    await expireBanner(tester);

    await poll(tester, 1);
    expect(banner, findsNothing, reason: 'lower count');
  });

  testWidgets('Banner action opens notifications, also from another page', (
    tester,
  ) async {
    unread = 0;
    await openHome(tester);
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push<void>(
          MaterialPageRoute(
            builder: (_) => const Scaffold(body: Text('Üst sayfa')),
          ),
        );
    await tester.pumpAndSettle();

    await poll(tester, 1);
    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();
    expect(find.text('Üst sayfa'), findsNothing);
    expect(selectedTab(tester), 'Bildirimler');

    // Bildirimler sekmesi açıkken eylem listeyi yeniden yükler.
    await expireBanner(tester);
    await poll(tester, 2);
    final before = listCalls;
    await tester.tap(find.text('Aç'));
    await tester.pumpAndSettle();
    expect(listCalls, before + 1);
  });

  testWidgets('A session change does not count as a new notification', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    unread = 1;
    await openHome(tester);

    unread = 4;
    await AccountApiClient().logout();
    await tester.pumpAndSettle();
    expect(banner, findsNothing);
  });
}
