import 'package:flutter/material.dart';

double? parseUsdPrice(String? value) {
  final input = value?.trim() ?? '';
  if (!RegExp(r'^\d+(?:[.,]\d{1,2})?$').hasMatch(input)) return null;
  final price = double.tryParse(input.replaceAll(',', '.'));
  return price != null && price > 0 && price < 1e16 ? price : null;
}

class PriceInput extends StatelessWidget {
  const PriceInput({
    super.key,
    required this.label,
    this.enabled = true,
    required this.onSaved,
  });

  final String label;
  final bool enabled;
  final ValueChanged<double> onSaved;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, suffixText: 'USD'),
      validator: (value) => parseUsdPrice(value) == null
          ? 'Sıfırdan büyük, en fazla iki ondalıklı bir tutar gir.'
          : null,
      onSaved: (value) => onSaved(parseUsdPrice(value)!),
    );
  }
}
