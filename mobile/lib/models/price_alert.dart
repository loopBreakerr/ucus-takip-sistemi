class PriceAlert {
  PriceAlert.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      userFlightId = json['userFlightId'] as int,
      targetPrice = (json['targetPrice'] as num).toDouble(),
      isActive = json['isActive'] as bool,
      isTriggered = json['isTriggered'] as bool;

  final int id;
  final int userFlightId;
  final double targetPrice;
  final bool isActive;
  final bool isTriggered;
}
