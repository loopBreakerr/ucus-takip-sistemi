import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/airport_coordinates.dart';
import '../models/nearby_aircraft.dart';
import '../services/account_api_client.dart';
import '../services/aircraft_api_client.dart';
import '../theme/sky_palette.dart';
import 'radar_dashboard.dart';

enum _AircraftAltitude {
  low('Alçak', Color(0xFFE8590C), '5.000 ft altı'),
  medium('Orta', Color(0xFF0D6EFD), '5.000–19.999 ft veya irtifa bilinmiyor'),
  high('Yüksek', Color(0xFF7048E8), '20.000 ft ve üzeri'),
  ground('Yerde', Color(0xFF8A8F98), 'Yerdeki uçak');

  const _AircraftAltitude(this.label, this.color, this.description);

  final String label;
  final Color color;
  final String description;

  static _AircraftAltitude forAircraft(NearbyAircraft aircraft) {
    final altitude = aircraft.altitudeFeet;
    if (aircraft.onGround) return ground;
    if (altitude != null && altitude < 5000) return low;
    if (altitude != null && altitude >= 20000) return high;
    return medium;
  }
}

class AircraftMapScreen extends StatefulWidget {
  const AircraftMapScreen({
    super.key,
    this.center = istanbulMapCenter,
    this.api,
    this.tileProvider,
  }) : onOpenAccount = null,
       flightNumber = null,
       active = true;

  const AircraftMapScreen.radar({
    super.key,
    required this.active,
    required VoidCallback this.onOpenAccount,
    this.center = istanbulMapCenter,
    this.api,
    this.tileProvider,
  }) : flightNumber = null;

  const AircraftMapScreen.track({
    super.key,
    required String this.flightNumber,
    this.center = istanbulMapCenter,
    this.api,
    this.tileProvider,
  }) : onOpenAccount = null,
       active = true;

  final LatLng center;
  final VoidCallback? onOpenAccount;
  final bool active;
  final String? flightNumber;
  final AircraftApiClient? api;
  final TileProvider? tileProvider;

  @override
  State<AircraftMapScreen> createState() => _AircraftMapScreenState();
}

class _AircraftMapScreenState extends State<AircraftMapScreen> {
  static const _nearbyRefresh = Duration(seconds: 30);
  static const _trackingRefresh = Duration(seconds: 20);
  static const _movementDelay = Duration(milliseconds: 600);

  final _map = MapController();
  final _radarSearch = TextEditingController();
  final _searchInput = TextEditingController();
  bool _searching = false;
  String? _searchMessage;
  final _aircraftPanelKey = GlobalKey();
  Completer<void>? _searchRequest;
  NearbyAircraft? _selectedAircraft;
  String? _searchError;
  int _sessionCheck = 0;
  bool _signedIn = false;
  bool _following = false;
  bool _expanded = false;
  bool _selectionIsStale = false;
  late final AircraftApiClient _api = widget.api ?? AircraftApiClient();
  late final TileLayer _tiles = TileLayer(
    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    userAgentPackageName: 'com.trackers.ucus_takip_mobile',
    panBuffer: 0,
    tileProvider: widget.tileProvider,
  );
  late final AppLifecycleListener _lifecycle;
  Timer? _nextLoad;
  Completer<void>? _request;
  NearbyAircraftResponse? _result;
  NearbyAircraft? _trackedAircraft;
  String? _callsign;
  String? _warning;
  bool _mapReady = false;
  bool _suspended = false;
  bool _loading = true;
  bool get _isRadar => widget.onOpenAccount != null;
  bool get _isTracking => widget.flightNumber != null;
  bool get _canSearch => !_isRadar && !_isTracking;
  bool get _canLoad => mounted && _mapReady && !_suspended && widget.active;

  @override
  void initState() {
    super.initState();
    if (_isRadar) {
      AccountApiClient.sessionChanges.addListener(_readSession);
      _readSession();
    }
    final lifecycleState = WidgetsBinding.instance.lifecycleState;
    _suspended =
        lifecycleState != null && lifecycleState != AppLifecycleState.resumed;
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        final suspended = state != AppLifecycleState.resumed;
        if (_suspended == suspended) return;
        _suspended = suspended;
        if (suspended) {
          _cancelLoad();
          _cancelSearch();
        } else {
          _load();
        }
      },
    );
  }

  @override
  void didUpdateWidget(covariant AircraftMapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active == widget.active) return;
    if (widget.active) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    } else {
      _cancelLoad();
      _cancelSearch();
    }
  }

  @override
  void dispose() {
    if (_isRadar) AccountApiClient.sessionChanges.removeListener(_readSession);
    _cancelLoad();
    _cancelSearch();
    _radarSearch.dispose();
    _searchInput.dispose();
    _lifecycle.dispose();
    _map.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  void _cancelLoad() {
    _nextLoad?.cancel();
    _request?.complete();
    _request = null;
  }

  Future<void> _readSession() async {
    final check = ++_sessionCheck;
    String? token;
    try {
      token = await AccountApiClient.readSessionToken();
    } on PlatformException {
      // Unavailable session storage leaves the radar in guest mode.
    } on MissingPluginException {
      // Session storage is unavailable on this platform.
    }
    if (!mounted || _sessionCheck != check) return;
    setState(() {
      _signedIn = token != null;
      if (!_signedIn) _following = false;
    });
  }

  void _cancelSearch() {
    _searchRequest?.complete();
    _searchRequest = null;
  }

  Future<void> _searchRadar(String input) async {
    final code = _normalizeCallsign(input);
    _cancelSearch();
    if (!RegExp(r'^[A-Z0-9]{2,8}$').hasMatch(code)) {
      setState(() => _searchError = 'Bir uçuş numarası veya çağrı kodu gir.');
      return;
    }
    FocusScope.of(context).unfocus();
    _radarSearch.text = code;
    final local = _result?.aircraft
        .where(
          (aircraft) => [
            aircraft.callsign,
            aircraft.registration,
            aircraft.hex,
          ].any((value) => value?.toUpperCase() == code),
        )
        .firstOrNull;
    if (local != null) {
      _selectAircraft(local);
      _centerRadar();
      return;
    }

    final request = Completer<void>();
    setState(() {
      _searchRequest = request;
      _searchError = null;
    });
    try {
      final aircraft = await _lookupRadarAircraft(code, request);
      if (!mounted || _searchRequest != request) return;
      _selectAircraft(aircraft);
      _centerRadar();
    } on AircraftApiException catch (error) {
      if (!mounted || _searchRequest != request) return;
      setState(() => _searchError = _errorMessage(error));
    } finally {
      if (mounted && _searchRequest == request) {
        setState(() => _searchRequest = null);
      }
    }
  }

  Future<NearbyAircraft> _lookupRadarAircraft(
    String code,
    Completer<void> request,
  ) async {
    if (RegExp(r'^[A-Z0-9]{2}[0-9]{1,4}$').hasMatch(code)) {
      try {
        return (await _api.byFlight(
          code,
          abortTrigger: request.future,
        )).aircraft;
      } on AircraftApiException catch (error) {
        if (_searchRequest != request ||
            (error.statusCode != 400 && error.statusCode != 404)) {
          rethrow;
        }
      }
    }
    return _api.byCallsign(code, abortTrigger: request.future);
  }

  LatLng _aircraftPosition(NearbyAircraft aircraft) =>
      LatLng(aircraft.latitude, aircraft.longitude);

  void _selectAircraft(NearbyAircraft aircraft) {
    setState(() {
      if (_selectedAircraft?.hex != aircraft.hex) _following = false;
      _selectedAircraft = aircraft;
      _selectionIsStale = false;
      _searchError = null;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final panelContext = _aircraftPanelKey.currentContext;
      if (!mounted || !widget.active || panelContext == null) return;
      Scrollable.ensureVisible(
        panelContext,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: MediaQuery.disableAnimationsOf(panelContext)
            ? Duration.zero
            : const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  void _centerRadar() {
    if (!_mapReady) return;
    final selected = _selectedAircraft;
    _map.move(
      selected == null ? widget.center : _aircraftPosition(selected),
      _map.camera.zoom,
    );
  }

  void _toggleRadarSize() {
    setState(() => _expanded = !_expanded);
    if (!_mapReady) return;
    final camera = _map.camera;
    final zoom = (camera.zoom + (_expanded ? -0.6 : 0.6)).clamp(5.0, 19.0);
    _map.move(camera.center, zoom);
    if (_following) _onPositionChanged(_map.camera, false);
  }

  void _toggleFollow() {
    if (!_signedIn || _selectedAircraft == null) return;
    setState(() => _following = !_following);
    if (_following) _centerRadar();
  }

  NearbyAircraft? _closestVisibleAircraft(List<NearbyAircraft> aircraft) {
    final camera = _map.camera;
    final bounds = camera.visibleBounds;
    const distance = Distance();
    NearbyAircraft? closest;
    var closestDistance = double.infinity;
    for (final candidate in aircraft) {
      final position = _aircraftPosition(candidate);
      if (candidate.onGround || !bounds.contains(position)) continue;
      final meters = distance(camera.center, position);
      if (meters < closestDistance) {
        closest = candidate;
        closestDistance = meters;
      }
    }
    return closest ??
        aircraft
            .where((candidate) => bounds.contains(_aircraftPosition(candidate)))
            .firstOrNull;
  }

  void _applyNearby(NearbyAircraftResponse result) {
    final selection = _selectedAircraft;
    final NearbyAircraft? updated;
    if (!_isRadar) {
      updated = null;
    } else if (selection == null) {
      updated = _closestVisibleAircraft(result.aircraft);
    } else {
      updated = result.aircraft
          .where((aircraft) => aircraft.hex == selection.hex)
          .firstOrNull;
    }
    setState(() {
      _result = result;
      _warning = null;
      if (_isRadar) {
        _selectedAircraft = updated ?? selection;
        _selectionIsStale = selection != null && updated == null;
      }
    });
    if (_following && updated != null) {
      _map.move(_aircraftPosition(updated), _map.camera.zoom);
    }
  }

  void _onPositionChanged(MapCamera camera, bool hasGesture) {
    if (!_canLoad || _isTracking || _api.rateLimitError != null) return;
    _cancelLoad();
    _nextLoad = Timer(_movementDelay, _load);
  }

  Future<void> _load() async {
    if (!_canLoad) return;
    _cancelLoad();
    _nextLoad = Timer(_isTracking ? _trackingRefresh : _nearbyRefresh, _load);
    if (_api.rateLimitError case final error?) {
      setState(() {
        _warning = _errorMessage(error);
        _loading = false;
      });
      return;
    }
    final request = _request = Completer<void>();
    setState(() => _loading = true);

    try {
      if (widget.flightNumber case final flightNumber?) {
        await _updateTrackedFlight(flightNumber, request);
      } else {
        final result = await _loadNearby(request.future);
        if (!mounted || _request != request) return;
        _applyNearby(result);
      }
    } on AircraftApiException catch (error) {
      if (!mounted || _request != request) return;
      if (_isTracking && error.statusCode == 400) _nextLoad?.cancel();
      setState(() {
        if (_isTracking && error.statusCode == 404) {
          _callsign ??= error.searchedCallsign;
          _trackedAircraft = null;
        }
        _warning = _errorMessage(error);
      });
    } finally {
      if (mounted && _request == request) {
        _request = null;
        setState(() => _loading = false);
      }
    }
  }

  /// Web'deki gibi: boşluklar atılır, Türkçe İ/ı de I sayılır, büyük harf.
  static String _normalizeCallsign(String value) => value
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll(RegExp('[İı]'), 'I')
      .toUpperCase();

  Future<void> _search() async {
    if (_searching || !_mapReady) return;
    final code = _normalizeCallsign(_searchInput.text);
    // Geçersiz girdi için istek atılmaz (ADSB.lol günlük sınırı).
    final problem = code.isEmpty
        ? 'Çağrı kodu yazın (örn. THY661).'
        : RegExp(r'^[A-Z0-9]{2,8}$').hasMatch(code)
        ? null
        : 'Çağrı kodu 2-8 harf ya da rakam olmalıdır.';
    if (problem != null) {
      setState(() => _searchMessage = problem);
      return;
    }
    _searchInput.text = code;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _searching = true;
      _searchMessage = null;
    });
    try {
      final aircraft = await _api.byCallsign(code);
      if (!mounted) return;
      // Haritayı taşımak, mevcut hareket mantığıyla çevredeki uçakları yükler.
      _map.move(
        LatLng(aircraft.latitude, aircraft.longitude),
        _map.camera.zoom,
      );
      _showDetails(aircraft);
    } on AircraftApiException catch (error) {
      if (!mounted) return;
      setState(
        () => _searchMessage = error.statusCode == 404
            ? 'Bulunamadı: $code çağrı koduyla havada bir uçak görünmüyor.'
            : _errorMessage(error),
      );
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Widget _searchBar() {
    final message = _searchMessage;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('callsignField'),
                  controller: _searchInput,
                  autocorrect: false,
                  enableSuggestions: false,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.search,
                  decoration: const InputDecoration(
                    labelText: 'Çağrı kodu',
                    hintText: 'THY661',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _search(),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: const Key('callsignSearch'),
                onPressed: _searching || _api.rateLimitError != null
                    ? null
                    : _search,
                child: const Text('Ara'),
              ),
            ],
          ),
          if (message != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _errorMessage(AircraftApiException error) =>
      switch (error.statusCode) {
        429 => '${error.message} Yenileme geçici olarak duraklatıldı.',
        404 when _isTracking => [
          error.message,
          if (_callsign case final callsign?) 'Aranan çağrı kodu: $callsign.',
          'Harfli çağrı kodları sefer numarasından bulunamayabilir.',
        ].join(' '),
        _ => error.message,
      };

  Future<void> _updateTrackedFlight(
    String flightNumber,
    Completer<void> request,
  ) async {
    final callsign = _callsign;
    final NearbyAircraft aircraft;
    final String searchedCallsign;
    if (callsign == null) {
      final result = await _api.byFlight(
        flightNumber,
        abortTrigger: request.future,
      );
      aircraft = result.aircraft;
      searchedCallsign = result.searchedCallsign;
    } else {
      aircraft = await _api.byCallsign(callsign, abortTrigger: request.future);
      searchedCallsign = callsign;
    }
    if (!mounted || _request != request) return;
    final position = LatLng(aircraft.latitude, aircraft.longitude);
    _map.move(position, _map.camera.zoom);
    setState(() {
      _callsign = searchedCallsign;
      _trackedAircraft = aircraft;
      _warning = null;
    });
  }

  Future<NearbyAircraftResponse> _loadNearby(Future<void> abortTrigger) {
    final camera = _map.camera;
    final center = camera.center;
    final bounds = camera.visibleBounds;
    const distance = Distance();
    final meters = [
      bounds.northEast,
      bounds.northWest,
      bounds.southEast,
      bounds.southWest,
    ].map((corner) => distance(center, corner)).reduce(math.max);
    final radiusNm = (meters / 1852).ceil().clamp(1, 250);

    return _api.nearby(
      latitude: center.latitude.clamp(-90.0, 90.0),
      longitude: (center.longitude + 180) % 360 - 180,
      radiusNm: radiusNm,
      abortTrigger: abortTrigger,
    );
  }

  Marker _marker(NearbyAircraft aircraft) {
    final color = _AircraftAltitude.forAircraft(aircraft).color;
    final selected = _isRadar && _selectedAircraft?.hex == aircraft.hex;
    final icon = Transform.rotate(
      angle: (aircraft.headingDegrees ?? 0) * math.pi / 180,
      child: Icon(Icons.flight, size: _isRadar ? (selected ? 22 : 15) : 24),
    );
    final point = _aircraftPosition(aircraft);
    if (_isRadar) {
      return Marker(
        point: point,
        width: selected ? 40 : 28,
        height: selected ? 40 : 28,
        child: Stack(
          clipBehavior: Clip.none,
          fit: StackFit.expand,
          children: [
            IconButton.filled(
              key: ValueKey(aircraft.hex),
              tooltip: aircraft.label,
              onPressed: () => _selectAircraft(aircraft),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: color,
                side: BorderSide(
                  color: selected ? const Color(0xFFFBBF24) : SkyPalette.border,
                  width: selected ? 2.5 : 1,
                ),
              ),
              icon: icon,
            ),
            if (selected)
              Positioned(
                left: -40,
                right: -40,
                bottom: 44,
                child: IgnorePointer(
                  child: Center(
                    child: DecoratedBox(
                      decoration: const ShapeDecoration(
                        color: SkyPalette.ink,
                        shape: StadiumBorder(),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          aircraft.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Color(0xFF9CDEFC),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return Marker(
      point: point,
      width: 44,
      height: 44,
      child: IconButton.filled(
        key: ValueKey(aircraft.hex),
        tooltip: aircraft.label,
        onPressed: () => _showDetails(aircraft),
        style: IconButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: color,
          side: const BorderSide(color: Colors.black26),
        ),
        icon: icon,
      ),
    );
  }

  void _showDetails(NearbyAircraft aircraft) {
    final altitude = aircraft.altitudeFeet;
    final speed = aircraft.groundSpeedKnots;
    final heading = aircraft.headingDegrees;
    final fields = {
      'Durum': aircraft.onGround ? 'Yerde' : 'Havada',
      'Tescil': aircraft.registration ?? '—',
      'Uçak tipi': aircraft.type ?? '—',
      'ICAO hex': aircraft.hex.toUpperCase(),
      'İrtifa': altitude == null ? '—' : '$altitude ft',
      'Yer hızı': speed == null ? '—' : '${speed.round()} kt',
      'Yön': heading == null ? '—' : '${heading.round() % 360}°',
      'Konum':
          '${aircraft.latitude.toStringAsFixed(4)}, '
          '${aircraft.longitude.toStringAsFixed(4)}',
    };
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          children: [
            Text(aircraft.label, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final field in fields.entries)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(field.key),
                trailing: Text(field.value),
              ),
          ],
        ),
      ),
    );
  }

  String _summary(NearbyAircraftResponse? result) {
    if (_isTracking) {
      final aircraft = _trackedAircraft;
      if (aircraft == null) return 'Uçak aranıyor…';
      final status = aircraft.onGround ? 'Yerde' : 'Havada';
      final altitude = aircraft.altitudeFeet;
      return [
        aircraft.label,
        status,
        if (altitude != null) '$altitude ft',
      ].join(' · ');
    }
    if (result == null) return 'Uçak verisi bekleniyor…';
    final time = result.fetchedAt.toLocal().toIso8601String().substring(11, 19);
    return '${result.count} uçak · $time';
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final trackedAircraft = _trackedAircraft;
    final selection = _selectedAircraft;
    final nearby = result?.aircraft ?? const <NearbyAircraft>[];
    final aircraft = _isTracking
        ? [?trackedAircraft]
        : _isRadar && selection != null
        ? [
            ...nearby.where((aircraft) => aircraft.hex != selection.hex),
            selection,
          ]
        : nearby;
    final hasResult = _isTracking ? trackedAircraft != null : result != null;
    final warning = _warning;
    final colors = Theme.of(context).colorScheme;

    final map = Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: widget.center,
            initialZoom: 8,
            minZoom: 5,
            maxZoom: 19,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onMapReady: () {
              _mapReady = true;
              _load();
            },
            onPositionChanged: (camera, hasGesture) {
              if (!_following) _onPositionChanged(camera, hasGesture);
              if (_following && hasGesture) {
                setState(() => _following = false);
                _onPositionChanged(camera, hasGesture);
              }
            },
          ),
          children: [
            _tiles,
            MarkerLayer(markers: aircraft.map(_marker).toList()),
          ],
        ),
        Positioned(
          bottom: 4,
          left: 4,
          right: 4,
          child: Align(
            alignment: Alignment.centerRight,
            child: Wrap(
              spacing: 4,
              alignment: WrapAlignment.end,
              children: [
                _attribution('ADSB.lol', 'https://www.adsb.lol/'),
                _attribution(
                  '© OpenStreetMap contributors',
                  'https://www.openstreetmap.org/copyright',
                ),
              ],
            ),
          ),
        ),
        if (!_isRadar)
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: IgnorePointer(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hasResult || warning == null)
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text(_summary(result)),
                      ),
                    ),
                  if (warning != null)
                    Card(
                      color: colors.errorContainer,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            hasResult
                                ? '$warning Son alınan veriler gösteriliyor.'
                                : warning,
                            style: TextStyle(color: colors.onErrorContainer),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (_loading)
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: LinearProgressIndicator(),
          ),
      ],
    );
    if (widget.onOpenAccount case final openAccount?) {
      return RadarDashboard(
        map: map,
        aircraftPanelKey: _aircraftPanelKey,
        searchController: _radarSearch,
        onSearch: _searchRadar,
        onExpand: _toggleRadarSize,
        onCenter: _centerRadar,
        onOpenAccount: openAccount,
        onFollow: _toggleFollow,
        expanded: _expanded,
        searching: _searchRequest != null,
        live: result != null && warning == null,
        signedIn: _signedIn,
        following: _following,
        aircraftLegend: const _AircraftLegend(compact: true),
        selectedAircraft: selection,
        selectionIsStale: _selectionIsStale || warning != null,
        searchError: _searchError,
        mapWarning: warning,
      );
    }
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_canSearch) _searchBar(),
        const _AircraftLegend(),
        Expanded(child: map),
      ],
    );

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: Text(widget.flightNumber ?? 'Canlı harita'),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            onPressed: !_mapReady || _loading || _api.rateLimitError != null
                ? null
                : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(child: content),
    );
  }

  Widget _attribution(String label, String url) => TextButton(
    style: TextButton.styleFrom(
      backgroundColor: Theme.of(context).colorScheme.surface,
      minimumSize: const Size(0, 32),
      padding: const EdgeInsets.symmetric(horizontal: 8),
    ),
    onPressed: () => launchUrl(Uri.parse(url)),
    child: Text(label, textAlign: TextAlign.center),
  );
}

class _AircraftLegend extends StatelessWidget {
  const _AircraftLegend({this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: compact
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        spacing: compact ? 8 : 16,
        runSpacing: 4,
        children: [
          for (final category in _AircraftAltitude.values)
            Tooltip(
              message: category.description,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: compact ? 6 : 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: category.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  SizedBox(width: compact ? 3 : 6),
                  Text(
                    category.label,
                    style: compact
                        ? theme.textTheme.labelSmall
                        : theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
