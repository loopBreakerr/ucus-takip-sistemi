import 'package:flutter/material.dart';

import '../models/nearby_aircraft.dart';
import '../theme/sky_palette.dart';

class RadarDashboard extends StatelessWidget {
  const RadarDashboard({
    super.key,
    required this.map,
    required this.aircraftPanelKey,
    required this.searchController,
    required this.onSearch,
    required this.onExpand,
    required this.onCenter,
    required this.onOpenAccount,
    required this.onFollow,
    required this.expanded,
    required this.searching,
    required this.live,
    required this.signedIn,
    required this.following,
    required this.aircraftLegend,
    this.selectedAircraft,
    this.selectionIsStale = false,
    this.searchError,
    this.mapWarning,
  });

  final Widget map;
  final GlobalKey aircraftPanelKey;
  final TextEditingController searchController;
  final ValueChanged<String> onSearch;
  final VoidCallback onExpand;
  final VoidCallback onCenter;
  final VoidCallback onOpenAccount;
  final VoidCallback onFollow;
  final bool expanded;
  final bool searching;
  final bool live;
  final bool signedIn;
  final bool following;
  final Widget aircraftLegend;
  final NearbyAircraft? selectedAircraft;
  final bool selectionIsStale;
  final String? searchError;
  final String? mapWarning;

  static BoxDecoration _panel({
    Color color = Colors.white,
    double radius = 24,
  }) => BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: SkyPalette.border),
    boxShadow: const [
      BoxShadow(color: SkyPalette.shadow, blurRadius: 20, offset: Offset(0, 6)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final viewport = MediaQuery.sizeOf(context);
    final maxWidth = expanded ? 752.0 : 620.0;
    const pageInset = 14.0;
    final height = (viewport.height * 0.54).clamp(310.0, 465.0);
    final mapWidth = viewport.width.clamp(0.0, maxWidth) - 2 * pageInset;
    final creditsFitBesideLegend =
        mapWidth >= MediaQuery.textScalerOf(context).scale(510);

    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    final selected = selectedAircraft;
    return Scaffold(
      backgroundColor: SkyPalette.canvas,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(pageInset, 6, pageInset, 18),
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(13),
                        gradient: const LinearGradient(
                          begin: Alignment.bottomLeft,
                          end: Alignment.topRight,
                          colors: [SkyPalette.primary, SkyPalette.bright],
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: SkyPalette.shadow,
                            blurRadius: 9,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.flight_takeoff_rounded,
                        size: 22,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Wrap(
                        spacing: 9,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'TRackers',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              color: SkyPalette.ink,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.7,
                            ),
                          ),
                          if (live)
                            const _RadarPill(
                              label: 'CANLI',
                              ink: Color(0xFF087153),
                              fill: Color(0xFFE5FAF1),
                            ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      onPressed: onOpenAccount,
                      tooltip: 'Hesabım',
                      style: IconButton.styleFrom(
                        backgroundColor: const Color(0xFFDAF0FD),
                        foregroundColor: SkyPalette.primary,
                      ),
                      icon: const Icon(Icons.person_outline_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                AnimatedContainer(
                  duration: duration,
                  curve: Curves.easeOutCubic,
                  height: height + (expanded ? 96 : 0),
                  decoration: _panel(color: SkyPalette.tint),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      map,
                      Positioned(
                        top: 12,
                        left: 12,
                        right: 12,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Material(
                              color: Colors.white.withValues(alpha: 0.94),
                              elevation: 3,
                              shadowColor: SkyPalette.shadow,
                              borderRadius: BorderRadius.circular(17),
                              child: TextField(
                                key: const Key('radarSearchField'),
                                controller: searchController,
                                textCapitalization:
                                    TextCapitalization.characters,
                                textInputAction: TextInputAction.search,
                                autocorrect: false,
                                onSubmitted: onSearch,
                                style: const TextStyle(
                                  color: SkyPalette.ink,
                                  fontWeight: FontWeight.w700,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Uçuş no veya çağrı kodu',
                                  prefixIcon: const Icon(
                                    Icons.search_rounded,
                                    color: SkyPalette.primary,
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 13,
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(17),
                                    borderSide: BorderSide.none,
                                  ),
                                  suffixIcon: searching
                                      ? const Padding(
                                          padding: EdgeInsets.all(15),
                                          child: SizedBox.square(
                                            dimension: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          ),
                                        )
                                      : IconButton(
                                          tooltip: 'Uçağı ara',
                                          onPressed: () =>
                                              onSearch(searchController.text),
                                          color: SkyPalette.primary,
                                          icon: const Icon(
                                            Icons.arrow_forward_rounded,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            if ((searchError ?? mapWarning) case final message?)
                              Card(
                                color: Colors.white,
                                margin: const EdgeInsets.only(bottom: 6),
                                child: Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Semantics(
                                    liveRegion: true,
                                    child: Text(
                                      message,
                                      style: TextStyle(
                                        color: theme.colorScheme.error,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: Column(
                                children: [
                                  _RadarMapButton(
                                    tooltip: 'Haritayı ortala',
                                    icon: Icons.my_location_rounded,
                                    onPressed: onCenter,
                                  ),
                                  const SizedBox(height: 6),
                                  _RadarMapButton(
                                    tooltip: expanded
                                        ? 'Haritayı küçült'
                                        : 'Haritayı genişlet',
                                    icon: expanded
                                        ? Icons.close_fullscreen_rounded
                                        : Icons.open_in_full_rounded,
                                    onPressed: onExpand,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: creditsFitBesideLegend ? 8 : 35,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: DecoratedBox(
                            decoration: _panel(radius: 12),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              child: aircraftLegend,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  key: aircraftPanelKey,
                  decoration: _panel(),
                  padding: const EdgeInsets.all(14),
                  child: selected == null
                      ? const Text(
                          'Bir uçağa dokunarak canlı bilgilerini görebilirsin.',
                        )
                      : _AircraftPanel(
                          aircraft: selected,
                          stale: selectionIsStale,
                          signedIn: signedIn,
                          following: following,
                          onFollow: onFollow,
                          onOpenAccount: onOpenAccount,
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RadarMapButton extends StatelessWidget {
  const _RadarMapButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filled(
    tooltip: tooltip,
    onPressed: onPressed,
    style: IconButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: SkyPalette.primary,
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: SkyPalette.border),
        borderRadius: BorderRadius.circular(13),
      ),
    ),
    icon: Icon(icon, size: 20),
  );
}

class _AircraftPanel extends StatelessWidget {
  const _AircraftPanel({
    required this.aircraft,
    required this.stale,
    required this.signedIn,
    required this.following,
    required this.onFollow,
    required this.onOpenAccount,
  });

  final NearbyAircraft aircraft;
  final bool stale;
  final bool signedIn;
  final bool following;
  final VoidCallback onFollow;
  final VoidCallback onOpenAccount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final altitude = aircraft.altitudeFeet;
    final speed = aircraft.groundSpeedKnots;
    const sunInk = Color(0xFF8A4800);
    const sunFill = Color(0xFFFFF6DE);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const CircleAvatar(
              backgroundColor: SkyPalette.tint,
              foregroundColor: SkyPalette.primary,
              child: Icon(Icons.flight_rounded),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    aircraft.label,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: SkyPalette.ink,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.4,
                    ),
                  ),
                  Text(
                    aircraft.registration ??
                        'ICAO · ${aircraft.hex.toUpperCase()}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: SkyPalette.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            _RadarPill(
              label: stale
                  ? 'Son konum'
                  : aircraft.onGround
                  ? 'Yerde'
                  : 'Havada',
              ink: sunInk,
              fill: sunFill,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _AircraftMetric(
                icon: Icons.flight_takeoff_rounded,
                label: 'İrtifa',
                value: altitude == null
                    ? '—'
                    : '${MaterialLocalizations.of(context).formatDecimal(altitude)} ft',
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _AircraftMetric(
                icon: Icons.speed_rounded,
                label: 'Hız',
                value: speed == null ? '—' : '${speed.round()} kt',
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _AircraftMetric(
                icon: Icons.flight_rounded,
                label: 'Model',
                value: aircraft.type ?? '—',
                accent: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (!signedIn) ...[
          Text(
            'Uçağı takip etmek için giriş yapman gerekiyor.',
            style: theme.textTheme.bodySmall?.copyWith(color: SkyPalette.muted),
          ),
          const SizedBox(height: 6),
        ],
        FilledButton.icon(
          onPressed: signedIn ? onFollow : onOpenAccount,
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 46),
            backgroundColor: signedIn
                ? SkyPalette.primary
                : const Color(0xFFFFB91D),
            foregroundColor: signedIn ? Colors.white : SkyPalette.ink,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(15),
            ),
          ),
          icon: Icon(
            signedIn
                ? (following
                      ? Icons.gps_off_rounded
                      : Icons.my_location_rounded)
                : Icons.lock_outline_rounded,
            size: 19,
          ),
          label: Text(
            signedIn
                ? (following ? 'Takibi durdur' : 'Uçağı takip et')
                : 'Giriş yap',
          ),
        ),
      ],
    );
  }
}

class _RadarPill extends StatelessWidget {
  const _RadarPill({
    required this.label,
    required this.ink,
    required this.fill,
  });

  final String label;
  final Color ink;
  final Color fill;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      color: fill,
      shape: StadiumBorder(
        side: BorderSide(color: ink.withValues(alpha: 0.17)),
      ),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.circle, color: ink, size: 6),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: ink, fontWeight: FontWeight.w800),
          ),
        ],
      ),
    ),
  );
}

class _AircraftMetric extends StatelessWidget {
  const _AircraftMetric({
    required this.icon,
    required this.label,
    required this.value,
    this.accent = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = accent ? const Color(0xFF8A4800) : SkyPalette.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 9),
      decoration: BoxDecoration(
        color: accent ? const Color(0xFFFFF9EA) : const Color(0xFFF1F8FC),
        border: Border.all(
          color: accent ? const Color(0xFFF6E4AA) : SkyPalette.border,
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              Icon(icon, size: 15, color: color),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(color: color),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              color: SkyPalette.ink,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
