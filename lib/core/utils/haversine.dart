import 'dart:math' as math;

/// Reusable WGS84 Haversine distance utility.
///
/// NOTE: Frontend distance computation is strictly informational for student UI
/// feedback. The authoritative verification is always executed server-side in
/// Firebase Cloud Functions.
class HaversineCalculator {
  HaversineCalculator._();

  static const double earthRadiusMeters = 6371000.0;

  static double _toRadians(double degrees) => degrees * math.pi / 180.0;

  /// Returns great-circle distance in meters between two GPS coordinates.
  static double distanceMeters({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);

    final rLat1 = _toRadians(lat1);
    final rLat2 = _toRadians(lat2);

    final sinDLat = math.sin(dLat / 2);
    final sinDLon = math.sin(dLon / 2);

    final a = sinDLat * sinDLat +
        math.cos(rLat1) * math.cos(rLat2) * sinDLon * sinDLon;
    final clamped = a.clamp(0.0, 1.0);
    final c = 2 * math.atan2(math.sqrt(clamped), math.sqrt(1.0 - clamped));

    return earthRadiusMeters * c;
  }

  /// Boundary condition: distance <= allowedRadiusMeters is ACCEPTED.
  static bool isWithinAllowedRadius({
    required double distanceMeters,
    required double allowedRadiusMeters,
  }) {
    if (!distanceMeters.isFinite || !allowedRadiusMeters.isFinite) {
      return false;
    }
    if (allowedRadiusMeters <= 0) {
      return false;
    }
    return distanceMeters <= allowedRadiusMeters;
  }

  /// Validates that latitude and longitude are within valid WGS84 bounds
  /// and not uninitialized Null Island (0, 0).
  static bool areValidCoordinates({
    required double latitude,
    required double longitude,
  }) {
    if (!latitude.isFinite || !longitude.isFinite) return false;
    if (latitude < -90.0 || latitude > 90.0) return false;
    if (longitude < -180.0 || longitude > 180.0) return false;
    if (latitude == 0.0 && longitude == 0.0) return false;
    return true;
  }
}
