import 'package:flutter/material.dart';

import '../models/flight_search_response.dart';
import '../services/alerts_api_client.dart';
import '../widgets/price_input.dart';

class AdminAlertsScreen extends StatefulWidget {
  const AdminAlertsScreen({super.key});

  @override
  State<AdminAlertsScreen> createState() => _AdminAlertsScreenState();
}

class _AdminAlertsScreenState extends State<AdminAlertsScreen> {
  final _api = AlertsApiClient();
  final _overrideForm = GlobalKey<FormState>();
  final _flightNumber = TextEditingController();
  DateTime? _date;
  double? _price;
  bool _busy = false;
  bool _failed = false;
  String? _feedback;

  @override
  void dispose() {
    _flightNumber.dispose();
    _api.close();
    super.dispose();
  }

  Future<void> _run(Future<String> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _feedback = null;
      _failed = false;
    });
    try {
      final message = await action();
      if (mounted) setState(() => _feedback = message);
    } on AlertsApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _failed = true;
        _feedback = error.message;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: DateTime(today.year - 2),
      lastDate: DateTime(today.year + 3),
      helpText: 'Kalkış tarihini seç',
    );
    if (mounted && date != null) setState(() => _date = date);
  }

  Future<void> _saveOverride() async {
    final form = _overrideForm.currentState!;
    if (!form.validate()) return;
    final date = _date;
    if (date == null) {
      _showMissingDate();
      return;
    }
    form.save();
    final flightNumber = _flightNumber.text.trim();
    final price = _price!;
    await _run(() async {
      await _api.setPriceOverride(flightNumber, apiDate(date), price);
      return '$flightNumber için sahte fiyat kaydedildi.';
    });
  }

  void _showMissingDate() {
    setState(() {
      _failed = true;
      _feedback = 'Kalkış tarihini seç.';
    });
  }

  Future<void> _removeOverride() async {
    final flight = _flightNumber.text.trim();
    if (flight.isEmpty || flight.length > 10) {
      setState(() {
        _failed = true;
        _feedback = 'En fazla 10 karakterlik bir sefer numarası gir.';
      });
      return;
    }
    final date = _date;
    if (date == null) {
      _showMissingDate();
      return;
    }
    await _run(() async {
      await _api.removePriceOverride(flight, apiDate(date));
      return '$flight için sahte fiyat kaldırıldı.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = _date;
    final feedback = _feedback;
    return Scaffold(
      appBar: AppBar(title: const Text('Alarmlar ve sahte fiyat')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : () => _run(_api.checkAlerts),
                  icon: const Icon(Icons.notifications_active_outlined),
                  label: const Text('Alarmları şimdi kontrol et'),
                ),
                const SizedBox(height: 20),
                Form(
                  key: _overrideForm,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _flightNumber,
                        enabled: !_busy,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'Sefer numarası',
                          hintText: 'TK 1865',
                        ),
                        validator: (value) {
                          final flight = value?.trim() ?? '';
                          return flight.isEmpty || flight.length > 10
                              ? 'En fazla 10 karakterlik bir sefer numarası gir.'
                              : null;
                        },
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _chooseDate,
                        icon: const Icon(Icons.calendar_today_outlined),
                        label: Text(
                          date == null ? 'Kalkış tarihi' : displayDate(date),
                        ),
                      ),
                      PriceInput(
                        label: 'Sahte fiyat',
                        enabled: !_busy,
                        onSaved: (price) => _price = price,
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.tonal(
                            onPressed: _busy ? null : _saveOverride,
                            child: const Text('Sahte fiyatı kaydet'),
                          ),
                          TextButton(
                            onPressed: _busy ? null : _removeOverride,
                            child: const Text('Sahte fiyatı kaldır'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (_busy) const LinearProgressIndicator(),
                if (feedback != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      feedback,
                      style: TextStyle(
                        color: _failed ? theme.colorScheme.error : null,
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
