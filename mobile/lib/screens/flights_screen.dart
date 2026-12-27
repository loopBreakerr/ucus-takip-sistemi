import 'package:flutter/material.dart';

import '../models/airport_option.dart';
import '../models/flight_search_response.dart';
import '../services/alerts_api_client.dart';
import '../services/flight_api_client.dart';
import '../services/user_flights_api_client.dart';
import '../theme/sky_palette.dart';
import '../widgets/flight_card.dart';
import '../widgets/flight_source_badge.dart';
import '../widgets/price_alert_overview.dart';
import 'flight_details_screen.dart';

class FlightsScreen extends StatefulWidget {
  const FlightsScreen({
    super.key,
    this.api,
    this.userFlightsApi,
    this.alertOverview,
  });

  final FlightApiClient? api;
  final UserFlightsApiClient? userFlightsApi;
  final ({
    AlertsApiClient api,
    VoidCallback onOpenSaved,
    VoidCallback onSignIn,
  })?
  alertOverview;

  @override
  State<FlightsScreen> createState() => _FlightsScreenState();
}

class _FlightsScreenState extends State<FlightsScreen> {
  final _fromText = TextEditingController(text: AirportOption.istanbul.city);
  final _toText = TextEditingController(text: AirportOption.rome.city);
  AirportOption? _from = AirportOption.istanbul;
  AirportOption? _to = AirportOption.rome;
  Future<List<AirportOption>>? _catalog;
  bool? _editingDeparture;
  String? _routeError;
  late final FlightApiClient _api;
  late DateTime _date;
  bool _loading = false;
  String? _error;
  FlightSearchResponse? _result;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? FlightApiClient();
    final now = DateTime.now();
    _date = DateTime(now.year, now.month, now.day + 1);
  }

  @override
  void dispose() {
    _fromText.dispose();
    _toText.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  Future<List<AirportOption>> _loadCatalog() =>
      _catalog ??= AirportOption.catalog().onError<FlutterError>(
        (error, stackTrace) => AirportOption.suggestions,
      );

  void _airportChanged(bool departure) {
    setState(() {
      if (departure) {
        _from = null;
      } else {
        _to = null;
      }
      _editingDeparture = departure;
      _routeError = null;
    });
  }

  void _selectAirport(bool departure, AirportOption airport) {
    setState(() {
      if (departure) {
        _from = airport;
        _fromText.text = airport.city;
      } else {
        _to = airport;
        _toText.text = airport.city;
      }
      _editingDeparture = null;
      _routeError = null;
    });
    FocusScope.of(context).unfocus();
  }

  AirportOption? _resolveAirport(List<AirportOption> catalog, String text) {
    final value = text.trim();
    if (value.isEmpty) return null;
    final matches = matchAirports(catalog, value);
    return matches
            .where((airport) => airport.code == value.toUpperCase())
            .firstOrNull ??
        (matches.length == 1 ? matches.single : null);
  }

  Future<void> _chooseDate() async {
    FocusScope.of(context).unfocus();
    setState(() => _editingDeparture = null);
    final today = DateUtils.dateOnly(DateTime.now());
    final selected = await showDialog<DateTime>(
      context: context,
      animationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
            ),
      builder: (context) {
        return DatePickerTheme(
          data: DatePickerThemeData(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            headerBackgroundColor: SkyPalette.primary,
            headerForegroundColor: Colors.white,
            dividerColor: SkyPalette.border,
            confirmButtonStyle: TextButton.styleFrom(
              backgroundColor: SkyPalette.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 22),
            ),
          ),
          child: DatePickerDialog(
            initialDate: _date.isBefore(today) ? today : _date,
            firstDate: today,
            lastDate: DateTime(today.year + 2, today.month, today.day),
            helpText: 'Uçuş tarihini seç',
            cancelText: 'Vazgeç',
            confirmText: 'Seç',
          ),
        );
      },
    );
    if (!mounted || selected == null) return;
    setState(() => _date = selected);
  }

  void _swapAirports() {
    FocusScope.of(context).unfocus();
    setState(() {
      final from = _from;
      final fromText = _fromText.text;
      _from = _to;
      _fromText.text = _toText.text;
      _to = from;
      _toText.text = fromText;
      _editingDeparture = null;
      _routeError = null;
    });
  }

  Future<void> _search() async {
    if (_loading) return;
    final date = _date;
    final fromText = _fromText.text;
    final toText = _toText.text;
    FocusScope.of(context).unfocus();
    setState(() => _loading = true);
    try {
      final catalog = (_from == null || _to == null)
          ? await _loadCatalog()
          : const <AirportOption>[];
      if (!mounted) return;
      final from = _from ?? _resolveAirport(catalog, fromText);
      final to = _to ?? _resolveAirport(catalog, toText);
      if (from == null || to == null) {
        setState(() {
          _editingDeparture = from == null;
          _routeError = from == null
              ? 'Kalkış havalimanını seç.'
              : 'Varış havalimanını seç.';
        });
        return;
      }
      if (from.code == to.code) {
        setState(() {
          _editingDeparture = null;
          _routeError = 'Kalkış ve varış farklı olmalı.';
        });
        return;
      }

      setState(() {
        _from = from;
        _fromText.text = from.city;
        _to = to;
        _toText.text = to.city;
        _editingDeparture = null;
        _routeError = null;
        _error = null;
        _result = null;
      });
      final result = await _api.search(
        from: from.code,
        to: to.code,
        date: date,
      );
      if (!mounted) return;
      setState(() => _result = result);
    } on FlightApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _airportField({required bool departure}) {
    final selected = departure ? _from : _to;
    final controller = departure ? _fromText : _toText;
    final theme = Theme.of(context);
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: SkyPalette.border),
    );
    return TextField(
      key: Key(departure ? 'fromField' : 'toField'),
      controller: controller,
      enabled: !_loading,
      onChanged: (_) => _airportChanged(departure),
      onTap: () {
        if (_editingDeparture != null && _editingDeparture != departure) {
          setState(() => _editingDeparture = null);
        }
        if (selected == null) return;
        controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: controller.text.length,
        );
      },
      textInputAction: departure
          ? TextInputAction.next
          : TextInputAction.search,
      onSubmitted: departure ? null : (_) => _search(),
      style: theme.textTheme.titleSmall?.copyWith(
        color: SkyPalette.ink,
        fontWeight: FontWeight.w800,
      ),
      decoration: InputDecoration(
        labelText: departure ? 'Kalkış' : 'Varış',
        floatingLabelBehavior: FloatingLabelBehavior.always,
        hintText: 'Şehir veya kod',
        suffixText: selected?.code,
        suffixStyle: theme.textTheme.labelSmall?.copyWith(
          color: SkyPalette.primary,
        ),
        prefixIcon: Icon(
          departure ? Icons.flight_takeoff_rounded : Icons.flight_land_rounded,
          size: 18,
          color: SkyPalette.primary,
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 34),
        filled: true,
        fillColor: SkyPalette.canvas,
        contentPadding: const EdgeInsets.fromLTRB(10, 14, 10, 14),
        enabledBorder: border,
        border: border,
      ),
    );
  }

  Widget _airportChoices(bool departure) {
    final query = (departure ? _fromText.text : _toText.text).trim();
    if (query.isEmpty) return const SizedBox.shrink();
    return FutureBuilder<List<AirportOption>>(
      future: _loadCatalog(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox.shrink();
        final options = matchAirports(snapshot.requireData, query).take(5);
        if (options.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: TextFieldTapRegion(
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  for (final airport in options)
                    ListTile(
                      dense: true,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      title: Text(airport.city),
                      subtitle: airport.name.isEmpty
                          ? null
                          : Text(airport.name),
                      trailing: Text(airport.code),
                      onTap: () => _selectAirport(departure, airport),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSearchForm() {
    final theme = Theme.of(context);
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final fromField = _airportField(departure: true);
    final toField = _airportField(departure: false);
    final swapButton = IconButton.filledTonal(
      onPressed: _loading ? null : _swapAirports,
      tooltip: 'Kalkış ve varışı değiştir',
      style: IconButton.styleFrom(
        backgroundColor: SkyPalette.tint,
        foregroundColor: SkyPalette.primary,
      ),
      icon: const Icon(Icons.swap_horiz_rounded),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: SkyPalette.border),
        borderRadius: BorderRadius.circular(26),
        boxShadow: const [
          BoxShadow(
            color: SkyPalette.shadow,
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final textWidth = MediaQuery.textScalerOf(context).scale(300);
              if (constraints.maxWidth >= textWidth) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: fromField),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(5, 8, 5, 0),
                      child: swapButton,
                    ),
                    Expanded(child: toField),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  fromField,
                  Align(alignment: Alignment.centerRight, child: swapButton),
                  toField,
                ],
              );
            },
          ),
          if (!_loading)
            if (_editingDeparture case final departure?)
              _airportChoices(departure),
          if (_routeError case final message?)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  message,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton(
            key: const Key('dateField'),
            onPressed: _loading ? null : _chooseDate,
            style: OutlinedButton.styleFrom(
              backgroundColor: SkyPalette.canvas,
              foregroundColor: SkyPalette.primary,
              side: const BorderSide(color: SkyPalette.border),
              minimumSize: const Size(0, 54),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.calendar_month_rounded, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Uçuş tarihi',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: SkyPalette.muted,
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: duration,
                        layoutBuilder: (child, previousChildren) => Stack(
                          alignment: Alignment.centerLeft,
                          children: [...previousChildren, ?child],
                        ),
                        child: Text(
                          displayDate(_date),
                          key: ValueKey(_date),
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: SkyPalette.ink,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.expand_more_rounded, size: 20),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const Key('searchButton'),
            onPressed: _loading ? null : _search,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 50),
              backgroundColor: SkyPalette.primary,
              foregroundColor: Colors.white,
              textStyle: const TextStyle(fontWeight: FontWeight.w700),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: AnimatedSwitcher(
              duration: duration,
              child: _loading
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.search_rounded, size: 20),
            ),
            label: AnimatedSize(
              duration: duration,
              curve: Curves.easeOut,
              child: Text(_loading ? 'Aranıyor…' : 'Biletleri ara'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPageTitle() {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.bottomLeft,
              end: Alignment.topRight,
              colors: [SkyPalette.primary, SkyPalette.bright],
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.travel_explore_rounded, color: Colors.white),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              'Bilet Ara',
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: SkyPalette.ink,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.6,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResultsHeader(FlightSearchResponse result) {
    final theme = Theme.of(context);
    final source = result.sourceLabel;
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Arama sonuçları',
            style: theme.textTheme.titleLarge?.copyWith(
              color: SkyPalette.ink,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${result.from} → ${result.to}',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: SkyPalette.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                '${displayDate(result.date)} · ${result.flights.length} sefer',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: SkyPalette.muted,
                ),
              ),
              if (source != null)
                FlightSourceBadge(
                  label: source,
                  isSimulated: result.isSimulated,
                ),
            ],
          ),
          if (result.isSimulated) ...[
            const SizedBox(height: 6),
            Text(
              'Fiyatlar ve saatler örnek veridir.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: const Color(0xFF7D4D00),
              ),
            ),
          ],
          if (result.flights.isEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: SkyPalette.border),
              ),
              child: const Text(
                'Sefer bulunamadı. Farklı bir rota veya tarih dene.',
                style: TextStyle(color: SkyPalette.ink),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final sourceLabel = result?.sourceLabel;
    return Scaffold(
      backgroundColor: SkyPalette.canvas,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildPageTitle(),
                        const SizedBox(height: 16),
                        _buildSearchForm(),
                        const SizedBox(height: 18),
                        if (_error != null)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .errorContainer,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _error!,
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onErrorContainer,
                                  ),
                                ),
                                TextButton(
                                  onPressed: _search,
                                  child: const Text('Tekrar dene'),
                                ),
                              ],
                            ),
                          ),
                        if (_error != null) const SizedBox(height: 14),
                        if (result == null && !_loading)
                          if (widget.alertOverview case final overview?)
                            PriceAlertOverview(
                              api: overview.api,
                              onOpenSaved: overview.onOpenSaved,
                              onSignIn: overview.onSignIn,
                            ),
                        if (result != null)
                          TweenAnimationBuilder<double>(
                            key: ObjectKey(result),
                            tween: Tween(begin: 0, end: 1),
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            curve: Curves.easeOut,
                            builder: (context, progress, child) => Opacity(
                              opacity: progress,
                              child: Transform.translate(
                                offset: Offset(0, 6 * (1 - progress)),
                                child: child,
                              ),
                            ),
                            child: _buildResultsHeader(result),
                          ),
                      ],
                    ),
                  ),
                ),
                if (result != null)
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: SliverList.separated(
                      itemCount: result.flights.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 14),
                      itemBuilder: (context, index) => FlightCard(
                        flight: result.flights[index],
                        from: result.from,
                        to: result.to,
                        onDetails: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => FlightDetailsScreen(
                              flight: result.flights[index],
                              from: result.from,
                              to: result.to,
                              sourceLabel: sourceLabel,
                              isSimulated: result.isSimulated,
                              userFlightsApi: widget.userFlightsApi,
                            ),
                          ),
                        ),
                      ),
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
