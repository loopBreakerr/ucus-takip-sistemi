import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../services/account_api_client.dart';
import '../services/aircraft_api_client.dart';
import '../services/alerts_api_client.dart';
import '../services/flight_api_client.dart';
import '../services/user_flights_api_client.dart';
import '../theme/sky_palette.dart';
import 'account_screen.dart';
import 'aircraft_map_screen.dart';
import 'flights_screen.dart';
import 'notifications_screen.dart';
import 'user_flights_screen.dart';

enum _HomeTab { radar, search, saved, notifications }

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
  _HomeTab _tab = _HomeTab.radar;
  int _unreadCount = 0;
  int _badgeRequest = 0;
  int _sessionRevision = 0;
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
    setState(() => _sessionRevision++);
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

  void _openAccount() {
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => const AccountScreen()));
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
    final showingRadar = _tab == _HomeTab.radar;
    final radarActive =
        showingRadar && (ModalRoute.isCurrentOf(context) ?? true);
    return PopScope(
      canPop: showingRadar,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !showingRadar) _select(_HomeTab.radar);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab.index,
          children: [
            TickerMode(
              enabled: radarActive,
              child: AircraftMapScreen.radar(
                api: _aircraftApi,
                tileProvider: widget.tileProvider,
                active: radarActive,
                onOpenAccount: _openAccount,
              ),
            ),
            TickerMode(
              enabled: _tab == _HomeTab.search,
              child: FlightsScreen(
                api: widget.api,
                userFlightsApi: widget.userFlightsApi,
                alertOverview: _tab == _HomeTab.search
                    ? (
                        api: _alertsApi,
                        onOpenSaved: () => _select(_HomeTab.saved),
                        onSignIn: _openAccount,
                      )
                    : null,
              ),
            ),
            // Liste ve hesap ekranı açıldığında güncel oturumu okur.
            if (_tab == _HomeTab.saved)
              UserFlightsScreen(
                key: ValueKey(_sessionRevision),
                api: widget.userFlightsApi,
                alertsApi: _alertsApi,
                aircraftApi: _aircraftApi,
                tileProvider: widget.tileProvider,
                onSignIn: _openAccount,
                onOpenSearch: () => _select(_HomeTab.search),
              )
            else
              const SizedBox.shrink(),
            if (_tab == _HomeTab.notifications)
              NotificationsScreen(
                key: ValueKey((_sessionRevision, _notificationsVersion)),
                api: _alertsApi,
                onSignIn: _openAccount,
                onUnreadCount: _updateBadge,
              )
            else
              const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: _buildNavigation(),
      ),
    );
  }

  Widget _buildNavigation() {
    final theme = NavigationBarThemeData(
      iconTheme: WidgetStateProperty.resolveWith((states) {
        return IconThemeData(
          size: 22,
          color: states.contains(WidgetState.selected)
              ? Colors.white
              : SkyPalette.muted,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith((states) {
        final selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          color: selected ? SkyPalette.primary : SkyPalette.muted,
        );
      }),
    );

    return ColoredBox(
      color: SkyPalette.canvas,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 568),
            child: DecoratedBox(
              decoration: const ShapeDecoration(
                color: Colors.white,
                shape: StadiumBorder(
                  side: BorderSide(color: SkyPalette.border),
                ),
                shadows: [
                  BoxShadow(
                    color: SkyPalette.shadow,
                    blurRadius: 20,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: NavigationBarTheme(
                data: theme,
                child: NavigationBar(
                  height: 66,
                  backgroundColor: Colors.transparent,
                  indicatorColor: SkyPalette.primary,
                  elevation: 0,
                  selectedIndex: _tab.index,
                  onDestinationSelected: (index) =>
                      _select(_HomeTab.values[index]),
                  destinations: [
                    const NavigationDestination(
                      icon: Icon(Icons.radar_rounded),
                      label: 'Harita',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.travel_explore_rounded),
                      label: 'Bilet Ara',
                    ),
                    const NavigationDestination(
                      icon: Icon(Icons.notifications_active_outlined),
                      selectedIcon: Icon(Icons.notifications_active_rounded),
                      label: 'Alarmlarım',
                    ),
                    NavigationDestination(
                      icon: _notificationIcon(Icons.notifications_outlined),
                      selectedIcon: _notificationIcon(Icons.notifications),
                      label: 'Bildirimler',
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
