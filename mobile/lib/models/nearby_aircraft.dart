class NearbyAircraft {
  NearbyAircraft.fromJson(Map<String, dynamic> json)
    : hex = json['hex'] as String,
      callsign = json['callsign'] as String?,
      registration = json['registration'] as String?,
      type = json['type'] as String?,
      latitude = (json['latitude'] as num).toDouble(),
      longitude = (json['longitude'] as num).toDouble(),
      altitudeFeet = json['altitudeFeet'] as int?,
      groundSpeedKnots = (json['groundSpeedKnots'] as num?)?.toDouble(),
      headingDegrees = (json['headingDegrees'] as num?)?.toDouble(),
      onGround = json['onGround'] as bool;

  final String hex;
  final String? callsign;
  final String? registration;
  final String? type;
  final double latitude;
  final double longitude;
  final int? altitudeFeet;
  final double? groundSpeedKnots;
  final double? headingDegrees;
  final bool onGround;

  String get label => callsign ?? registration ?? hex.toUpperCase();
}

class NearbyAircraftResponse {
  NearbyAircraftResponse.fromJson(Map<String, dynamic> json)
    : count = json['count'] as int,
      fetchedAt = DateTime.parse(json['fetchedAt'] as String),
      aircraft = (json['aircraft'] as List<dynamic>)
          .map(
            (entry) => NearbyAircraft.fromJson(entry as Map<String, dynamic>),
          )
          .toList(growable: false);

  final int count;
  final DateTime fetchedAt;
  final List<NearbyAircraft> aircraft;
}
