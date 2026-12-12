class FlightNotification {
  FlightNotification.fromJson(Map<String, dynamic> json)
    : id = json['id'] as int,
      message = json['message'] as String,
      isRead = json['isRead'] as bool,
      createdAt = DateTime.parse(json['createdAt'] as String).toLocal();

  final int id;
  final String message;
  final bool isRead;
  final DateTime createdAt;
}
