import 'package:flutter/material.dart';

import '../models/flight_search_response.dart';
import '../services/flight_api_client.dart';
import '../widgets/flight_card.dart';
import '../widgets/flight_source_badge.dart';
import 'account_screen.dart';
import 'flight_details_screen.dart';

class FlightsScreen extends StatefulWidget {
  const FlightsScreen({super.key, this.api});
  final FlightApiClient? api;

  @override
  State<FlightsScreen> createState() => _FlightsScreenState();
}

class _FlightsScreenState extends State<FlightsScreen> {
  final _formKey = GlobalKey<FormState>();
  final _from = TextEditingController(text: 'IST');
  final _to = TextEditingController(text: 'FCO');
  final _dateText = TextEditingController();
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
    _dateText.text = displayDate(_date);
  }

  @override
  void dispose() {
    _from.dispose();
    _to.dispose();
    _dateText.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  String? _airportError(String? value) =>
      RegExp(r'^[A-Za-z]{3}$').hasMatch(value?.trim() ?? '')
      ? null
      : '3 harfli kod gir (örn. IST).';

  Future<void> _chooseDate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final selected = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(today) ? today : _date,
      firstDate: today,
      lastDate: DateTime(today.year + 2, today.month, today.day),
      helpText: 'Uçuş tarihini seç',
      cancelText: 'Vazgeç',
      confirmText: 'Seç',
    );
    if (!mounted || selected == null) return;
    setState(() {
      _date = selected;
      _dateText.text = displayDate(selected);
    });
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

  InputDecoration _decoration(
    String label,
    IconData icon, {
    String? hint,
    IconData? trailingIcon,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: Color(0xFFE2E7FF)),
    );

    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 20),
      suffixIcon: trailingIcon == null ? null : Icon(trailingIcon),
      errorMaxLines: 3,
      filled: true,
      fillColor: const Color(0xFFFAF8FF),
      border: border,
      enabledBorder: border,
    );
  }

  Widget _buildSearchForm() {
    final fromField = TextFormField(
      key: const Key('fromField'),
      controller: _from,
      enabled: !_loading,
      textCapitalization: TextCapitalization.characters,
      autocorrect: false,
      decoration: _decoration(
        'Kalkış kodu',
        Icons.flight_takeoff_rounded,
        hint: 'IST',
      ),
      validator: _airportError,
      textInputAction: TextInputAction.next,
    );
    final toField = TextFormField(
      key: const Key('toField'),
      controller: _to,
      enabled: !_loading,
      textCapitalization: TextCapitalization.characters,
      autocorrect: false,
      decoration: _decoration(
        'Varış kodu',
        Icons.flight_land_rounded,
        hint: 'FCO',
      ),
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFEAEDFF)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Form(
        key: _formKey,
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
            TextFormField(
              key: const Key('dateField'),
              controller: _dateText,
              readOnly: true,
              enabled: !_loading,
              decoration: _decoration(
                'Uçuş tarihi',
                Icons.calendar_month_rounded,
                trailingIcon: Icons.expand_more_rounded,
              ),
              onTap: _chooseDate,
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              key: const Key('searchButton'),
              onPressed: _loading ? null : _search,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.search_rounded),
              label: Text(_loading ? 'Aranıyor…' : 'Uçuş Ara'),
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
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: CustomScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Uçuş Takip',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => const AccountScreen(),
                                ),
                              ),
                              icon: const Icon(Icons.account_circle_outlined),
                              label: const Text('Hesabım'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _buildSearchForm(),
                        const SizedBox(height: 20),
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
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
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
