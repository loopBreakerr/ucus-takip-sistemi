class UserFlight {
  UserFlight.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      flightNumber = json['flightNumber'] as String,
      airline = json['airline'] as String,
      from = json['from'] as String,
      to = json['to'] as String,
      departureTime = DateTime.parse(json['departureTime'] as String),
      arrivalTime = DateTime.parse(json['arrivalTime'] as String),
      price = (json['price'] as num?)?.toDouble(),
      currency = json['currency'] as String?;

  final int id;
  final String flightNumber;
  final String airline;
  final String from;
  final String to;
  final DateTime departureTime;
  final DateTime arrivalTime;
  final double? price;
  final String? currency;
}
