import 'package:flutter/material.dart';

import '../models/flight_search_response.dart';
import '../services/flight_api_client.dart';
import '../services/user_flights_api_client.dart';
import '../theme/sky_palette.dart';
import '../widgets/flight_card.dart';
import '../widgets/flight_source_badge.dart';
import 'flight_details_screen.dart';

class FlightsScreen extends StatefulWidget {
  const FlightsScreen({super.key, this.api, this.userFlightsApi});
  final FlightApiClient? api;
  final UserFlightsApiClient? userFlightsApi;

  @override
  State<FlightsScreen> createState() => _FlightsScreenState();
}

class _FlightsScreenState extends State<FlightsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _from = TextEditingController(text: 'IST');
  final _to = TextEditingController(text: 'FCO');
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
    _from.dispose();
    _to.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  String? _airportError(String? value) =>
      RegExp(r'^[A-Za-z]{3}$').hasMatch(value?.trim() ?? '')
      ? null
      : '3 harfli kod gir (örn. IST).';

  Future<void> _chooseDate() async {
    FocusScope.of(context).unfocus();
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
            headerBackgroundColor: SkyPalette.tint,
            headerForegroundColor: SkyPalette.ink,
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
    final from = _from.text;
    _from.text = _to.text;
    _to.text = from;
  }

  Future<void> _search() async {
    if (_loading || !_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final from = _from.text.trim().toUpperCase();
    final to = _to.text.trim().toUpperCase();
    final date = _date;
    _from.text = from;
    _to.text = to;
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    try {
      final result = await _api.search(from: from, to: to, date: date);
      if (!mounted) return;
      setState(() => _result = result);
    } on FlightApiException catch (error) {
      if (!mounted) return;
      setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _decoration(String label, IconData icon, String hint) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: SkyPalette.border),
    );

    return InputDecoration(
      labelText: label,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20, color: SkyPalette.primary),
      errorMaxLines: 3,
      filled: true,
      fillColor: SkyPalette.canvas,
      border: border,
      enabledBorder: border,
    );
  }

  Widget _buildSearchForm() {
    final theme = Theme.of(context);
    final airportCodeStyle = theme.textTheme.titleMedium?.copyWith(
      color: SkyPalette.ink,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.6,
    );
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    final fromField = TextFormField(
      key: const Key('fromField'),
      controller: _from,
      enabled: !_loading,
      style: airportCodeStyle,
      textCapitalization: TextCapitalization.characters,
      autocorrect: false,
      decoration: _decoration(
        'Kalkış kodu',
        Icons.flight_takeoff_rounded,
        'IST',
      ),
      validator: _airportError,
      textInputAction: TextInputAction.next,
    );
    final toField = TextFormField(
      key: const Key('toField'),
      controller: _to,
      enabled: !_loading,
      style: airportCodeStyle,
      textCapitalization: TextCapitalization.characters,
      autocorrect: false,
      decoration: _decoration('Varış kodu', Icons.flight_land_rounded, 'FCO'),
      validator: (value) {
        final error = _airportError(value);
        if (error != null) return error;
        return value!.trim().toUpperCase() == _from.text.trim().toUpperCase()
            ? 'Kalkış ve varış farklı olmalı.'
            : null;
      },
      textInputAction: TextInputAction.done,
      onFieldSubmitted: (_) => _search(),
    );

    return Container(
      padding: const EdgeInsets.all(16),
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
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Bilet ara',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.35,
                      color: SkyPalette.ink,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  onPressed: _loading ? null : _swapAirports,
                  tooltip: 'Kalkış ve varışı değiştir',
                  style: IconButton.styleFrom(
                    backgroundColor: SkyPalette.tint,
                    foregroundColor: SkyPalette.primary,
                  ),
                  icon: const Icon(Icons.swap_horiz_rounded),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final textWidth = MediaQuery.textScalerOf(context).scale(300);
                if (constraints.maxWidth >= textWidth) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: fromField),
                      const SizedBox(width: 12),
                      Expanded(child: toField),
                    ],
                  );
                }
                return Column(
                  children: [fromField, const SizedBox(height: 12), toField],
                );
              },
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              key: const Key('dateField'),
              onPressed: _loading ? null : _chooseDate,
              style: OutlinedButton.styleFrom(
                backgroundColor: SkyPalette.canvas,
                foregroundColor: SkyPalette.primary,
                side: const BorderSide(color: SkyPalette.border),
                minimumSize: const Size(0, 50),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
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
                        Text('Uçuş tarihi', style: theme.textTheme.labelMedium),
                        AnimatedSwitcher(
                          duration: duration,
                          layoutBuilder: (child, previousChildren) => Stack(
                            alignment: Alignment.centerLeft,
                            children: [...previousChildren, ?child],
                          ),
                          child: Text(
                            displayDate(_date),
                            key: ValueKey(_date),
                            style: theme.textTheme.titleSmall,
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
                child: Text(_loading ? 'Aranıyor…' : 'Uçuş Ara'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
                        _buildSearchForm(),
                        const SizedBox(height: 14),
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
                        if (result != null) ...[
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${result.from} → ${result.to}',
                                style: theme.textTheme.titleLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (sourceLabel != null)
                                FlightSourceBadge(
                                  label: sourceLabel,
                                  isSimulated: result.isSimulated,
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${displayDate(result.date)} · ${result.flights.length} sefer',
                            style: const TextStyle(color: Color(0xFF596474)),
                          ),
                          if (result.isSimulated) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Fiyatlar ve saatler örnek veridir.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: const Color(0xFF684000),
                              ),
                            ),
                          ],
                          if (result.flights.isEmpty)
                            const Padding(
                              padding: EdgeInsets.only(top: 20),
                              child: Text(
                                'Sefer bulunamadı. Farklı bir rota veya tarih dene.',
                              ),
                            ),
                        ],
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
