import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../services/account_api_client.dart';
import '../services/aircraft_api_client.dart';
import '../services/alerts_api_client.dart';
import '../services/flight_api_client.dart';
import '../services/user_flights_api_client.dart';
import 'account_screen.dart';
import 'flights_screen.dart';
import 'notifications_screen.dart';
import 'user_flights_screen.dart';

enum _HomeTab { search, saved, notifications, account }

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.api,
    this.aircraftApi,
    this.userFlightsApi,
    this.alertsApi,
    this.tileProvider,
  });

  final FlightApiClient? api;
  final AircraftApiClient? aircraftApi;
  final UserFlightsApiClient? userFlightsApi;
  final AlertsApiClient? alertsApi;
  final TileProvider? tileProvider;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _aircraftApi = widget.aircraftApi ?? AircraftApiClient();
  late final _alertsApi = widget.alertsApi ?? AlertsApiClient();
  late final AppLifecycleListener _lifecycle;
  Timer? _badgeTimer;
  _HomeTab _tab = _HomeTab.search;
  int _unreadCount = 0;
  int _badgeRequest = 0;
  // Son bilinen okunmamış sayı. null iken (ilk yükleme, oturum değişimi)
  // karşılaştıracak bir değer olmadığı için banner gösterilmez.
  int? _knownUnread;
  int _notificationsVersion = 0;

  @override
  void initState() {
    super.initState();
    AccountApiClient.sessionChanges.addListener(_sessionChanged);
    _lifecycle = AppLifecycleListener(
      onResume: _startBadgePolling,
      onPause: _stopBadgePolling,
      onHide: _stopBadgePolling,
    );
    _startBadgePolling();
  }

  @override
  void dispose() {
    AccountApiClient.sessionChanges.removeListener(_sessionChanged);
    _lifecycle.dispose();
    _stopBadgePolling();
    if (widget.aircraftApi == null) _aircraftApi.close();
    if (widget.alertsApi == null) _alertsApi.close();
    super.dispose();
  }

  // Banner yalnızca uygulama açıkken çalışır: arka planda yenileme durur,
  // uygulama kapalıyken de hiçbir şey yapılmaz (push bildirimi yoktur).
  void _startBadgePolling() {
    _stopBadgePolling();
    _refreshBadge();
    _badgeTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _refreshBadge(),
    );
  }

  void _stopBadgePolling() => _badgeTimer?.cancel();

  void _sessionChanged() {
    _updateBadge(0);
    _knownUnread = null;
    _refreshBadge();
  }

  void _updateBadge(int count) {
    _badgeRequest++;
    _knownUnread = count;
    if (count != _unreadCount) setState(() => _unreadCount = count);
  }

  Future<void> _refreshBadge() async {
    final request = ++_badgeRequest;
    try {
      final count = await _alertsApi.unreadCount();
      if (!mounted || request != _badgeRequest) return;
      final previous = _knownUnread;
      _updateBadge(count);
      if (previous != null && count > previous) _showNewNotificationBanner();
    } on AlertsApiException catch (error) {
      if (error.statusCode == 401 && mounted && request == _badgeRequest) {
        _updateBadge(0);
        _knownUnread = null;
      }
    }
  }

  void _showNewNotificationBanner() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Yeni bildirim var'),
          // Eylemli SnackBar varsayılan olarak ekranda kalır; süresi dolsun.
          persist: false,
          action: SnackBarAction(label: 'Aç', onPressed: _openNotifications),
        ),
      );
  }

  void _openNotifications() {
    if (!mounted) return;
    // Sefer detayı gibi üstte açık bir sayfa varsa önce ana ekrana dönülür.
    final home = ModalRoute.of(context);
    Navigator.of(context).popUntil((route) => route == home);
    if (_tab == _HomeTab.notifications) {
      // Sekme zaten açık: yeni anahtar listeyi baştan yükler.
      setState(() => _notificationsVersion++);
    } else {
      _select(_HomeTab.notifications);
    }
  }

  void _select(_HomeTab tab) {
    if (_tab == tab) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _tab = tab);
    if (tab != _HomeTab.notifications) _refreshBadge();
  }

  Widget _notificationIcon(IconData icon) {
    return Badge.count(
      count: _unreadCount,
      isLabelVisible: _unreadCount > 0,
      child: Icon(icon),
    );
  }

  @override
  Widget build(BuildContext context) {
    final searching = _tab == _HomeTab.search;
    return PopScope(
      canPop: searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !searching) _select(_HomeTab.search);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab.index,
          children: [
            TickerMode(
              enabled: searching,
              child: FlightsScreen(
                api: widget.api,
                aircraftApi: _aircraftApi,
                userFlightsApi: widget.userFlightsApi,
                tileProvider: widget.tileProvider,
                active: searching,
              ),
            ),
            // Liste ve hesap ekranı açıldığında güncel oturumu okur.
            if (_tab == _HomeTab.saved)
              UserFlightsScreen(
                api: widget.userFlightsApi,
                alertsApi: _alertsApi,
                aircraftApi: _aircraftApi,
                tileProvider: widget.tileProvider,
                onSignIn: () => _select(_HomeTab.account),
              )
            else
              const SizedBox.shrink(),
            if (_tab == _HomeTab.notifications)
              NotificationsScreen(
                key: ValueKey(_notificationsVersion),
                api: _alertsApi,
                onSignIn: () => _select(_HomeTab.account),
                onUnreadCount: _updateBadge,
              )
            else
              const SizedBox.shrink(),
            if (_tab == _HomeTab.account)
              const AccountScreen()
            else
              const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab.index,
          onDestinationSelected: (index) => _select(_HomeTab.values[index]),
          destinations: [
            const NavigationDestination(
              icon: Icon(Icons.search),
              label: 'Uçuş Ara',
            ),
            const NavigationDestination(
              icon: Icon(Icons.bookmarks_outlined),
              selectedIcon: Icon(Icons.bookmarks),
              label: 'Uçuşlarım',
            ),
            NavigationDestination(
              icon: _notificationIcon(Icons.notifications_outlined),
              selectedIcon: _notificationIcon(Icons.notifications),
              label: 'Bildirimler',
            ),
            const NavigationDestination(
              icon: Icon(Icons.account_circle_outlined),
              selectedIcon: Icon(Icons.account_circle),
              label: 'Hesabım',
            ),
          ],
        ),
      ),
    );
  }
}
