import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/airport_coordinates.dart';
import '../models/nearby_aircraft.dart';
import '../services/aircraft_api_client.dart';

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
  }) : onExpand = null,
       flightNumber = null,
       active = true;

  const AircraftMapScreen.preview({
    super.key,
    required this.center,
    required VoidCallback this.onExpand,
    required this.active,
    this.api,
    this.tileProvider,
  }) : flightNumber = null;

  const AircraftMapScreen.track({
    super.key,
    required String this.flightNumber,
    this.center = istanbulMapCenter,
    this.api,
    this.tileProvider,
  }) : onExpand = null,
       active = true;

  final LatLng center;
  final VoidCallback? onExpand;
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
  final _searchInput = TextEditingController();
  bool _searching = false;
  String? _searchMessage;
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
  bool get _isPreview => widget.onExpand != null;
  bool get _isTracking => widget.flightNumber != null;
  // Elle arama yalnızca tam ekran haritada; önizleme ve sefer takibinde yok.
  bool get _canSearch => !_isPreview && !_isTracking;
  bool get _canLoad => mounted && _mapReady && !_suspended && widget.active;

  @override
  void initState() {
    super.initState();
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
    }
  }

  @override
  void dispose() {
    _cancelLoad();
    _lifecycle.dispose();
    _map.dispose();
    _searchInput.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  void _cancelLoad() {
    _nextLoad?.cancel();
    _request?.complete();
    _request = null;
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
        setState(() {
          _result = result;
          _warning = null;
        });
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
    final icon = Transform.rotate(
      angle: (aircraft.headingDegrees ?? 0) * math.pi / 180,
      child: Icon(Icons.flight, size: _isPreview ? 14 : 24),
    );
    return Marker(
      point: LatLng(aircraft.latitude, aircraft.longitude),
      width: _isPreview ? 20 : 44,
      height: _isPreview ? 20 : 44,
      child: _isPreview
          ? CircleAvatar(
              backgroundColor: Colors.white,
              foregroundColor: color,
              child: icon,
            )
          : IconButton.filled(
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
    if (_isPreview) return '${result.count} uçak';
    final time = result.fetchedAt.toLocal().toIso8601String().substring(11, 19);
    return '${result.count} uçak · $time';
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final trackedAircraft = _trackedAircraft;
    final aircraft = _isTracking ? [?trackedAircraft] : result?.aircraft ?? [];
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
            interactionOptions: InteractionOptions(
              flags: _isPreview
                  ? InteractiveFlag.none
                  : InteractiveFlag.all & ~InteractiveFlag.rotate,
            ),
            onMapReady: () {
              _mapReady = true;
              _load();
            },
            onPositionChanged: _onPositionChanged,
          ),
          children: [
            _tiles,
            MarkerLayer(markers: aircraft.map(_marker).toList()),
          ],
        ),
        if (widget.onExpand case final onExpand?)
          Positioned.fill(
            child: Semantics(
              button: true,
              label: 'Canlı haritayı tam ekran aç',
              child: GestureDetector(
                key: const Key('expandAircraftMap'),
                behavior: HitTestBehavior.opaque,
                onTap: onExpand,
              ),
            ),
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
    const legend = _AircraftLegend();
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_canSearch) _searchBar(),
        if (!_isPreview) legend,
        Expanded(child: map),
        if (_isPreview) legend,
      ],
    );
    if (_isPreview) return content;

    return Scaffold(
      // Arama alanı üstte; klavye açılınca harita küçülüp yeniden yüklenmesin.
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
  const _AircraftLegend();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [
          for (final category in _AircraftAltitude.values)
            Tooltip(
              message: category.description,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: category.color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(category.label, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
