import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

import '../services/aircraft_api_client.dart';
import '../services/flight_api_client.dart';
import '../services/user_flights_api_client.dart';
import 'account_screen.dart';
import 'flights_screen.dart';
import 'user_flights_screen.dart';

enum _HomeTab { search, saved, account }

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    this.api,
    this.aircraftApi,
    this.userFlightsApi,
    this.tileProvider,
  });

  final FlightApiClient? api;
  final AircraftApiClient? aircraftApi;
  final UserFlightsApiClient? userFlightsApi;
  final TileProvider? tileProvider;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final _aircraftApi = widget.aircraftApi ?? AircraftApiClient();
  _HomeTab _tab = _HomeTab.search;

  @override
  void dispose() {
    if (widget.aircraftApi == null) _aircraftApi.close();
    super.dispose();
  }

  void _select(_HomeTab tab) {
    if (_tab == tab) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _tab = tab);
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
                aircraftApi: _aircraftApi,
                tileProvider: widget.tileProvider,
                onSignIn: () => _select(_HomeTab.account),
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
          destinations: const [
            NavigationDestination(icon: Icon(Icons.search), label: 'Uçuş Ara'),
            NavigationDestination(
              icon: Icon(Icons.bookmarks_outlined),
              selectedIcon: Icon(Icons.bookmarks),
              label: 'Uçuşlarım',
            ),
            NavigationDestination(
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
