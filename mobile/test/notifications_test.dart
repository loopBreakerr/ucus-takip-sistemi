import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ucus_takip_mobile/screens/notifications_screen.dart';
import 'package:ucus_takip_mobile/services/alerts_api_client.dart';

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
}
