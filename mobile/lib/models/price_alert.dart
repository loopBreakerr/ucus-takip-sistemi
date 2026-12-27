import 'flight_search_response.dart';

class PriceAlert {
  PriceAlert.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      userFlightId = json['userFlightId'] as int,
      targetPrice = (json['targetPrice'] as num).toDouble(),
      isActive = json['isActive'] as bool,
      isTriggered = json['isTriggered'] as bool,
      // Sefer henüz kontrol edilmediyse (ya da eski API yanıtında) null.
      lastPrice = (json['lastPrice'] as num?)?.toDouble(),
      lastCurrency = json['lastCurrency'] as String?,
      lastCheckedAt = DateTime.tryParse(json['lastCheckedAt'] as String? ?? '')
          ?.toLocal(),
      flightNumber = json['flightNumber'] as String?,
      from = json['from'] as String?,
      to = json['to'] as String?,
      currency = (json['currency'] as String?) ?? 'USD';

  final int id;
  final int userFlightId;
  final double targetPrice;
  final bool isActive;
  final bool isTriggered;
  final double? lastPrice;
  final String? lastCurrency;
  final DateTime? lastCheckedAt;
  final String? flightNumber;
  final String? from;
  final String? to;
  final String currency;

  /// Web'deki metinle aynı: "Son fiyat: 35 USD (27.12.2026 13:13)".
  String get lastPriceText {
    final price = lastPrice;
    final checkedAt = lastCheckedAt;
    if (price == null || checkedAt == null) return 'Henüz kontrol edilmedi';
    final amount = price.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
    return 'Son fiyat: $amount ${lastCurrency ?? 'USD'} '
        '(${displayDate(checkedAt)} ${displayTime(checkedAt)})';
  }
}
