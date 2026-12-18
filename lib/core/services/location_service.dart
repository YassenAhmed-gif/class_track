import 'package:equatable/equatable.dart';
import 'package:geolocator/geolocator.dart';
import '../exceptions/app_exception.dart';
import '../utils/haversine.dart';

class DeviceLocation extends Equatable {
  const DeviceLocation({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.isMocked,
    required this.capturedAt,
  });

  final double latitude;
  final double longitude;
  final double accuracyMeters;
  final bool isMocked;
  final DateTime capturedAt;

  @override
  List<Object?> get props => [
        latitude,
        longitude,
        accuracyMeters,
        isMocked,
        capturedAt,
      ];
}

abstract class LocationService {
  Future<DeviceLocation> getCurrentLocation();
}

class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  @override
  Future<DeviceLocation> getCurrentLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw const LocationException(
        code: 'location-service-disabled',
        message:
            'Location services (GPS) are disabled. Please enable GPS to continue.',
      );
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw const LocationException(
        code: 'location-permission-denied',
        message:
            'Location permission is required to verify classroom attendance.',
      );
    }

    if (permission == LocationPermission.deniedForever) {
      throw const LocationException(
        code: 'location-permission-denied-forever',
        message:
            'Location permission is permanently denied. Enable it in device settings.',
      );
    }

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 15),
        ),
      );

      if (!HaversineCalculator.areValidCoordinates(
        latitude: position.latitude,
        longitude: position.longitude,
      )) {
        throw const LocationException(
          code: 'invalid-coordinates',
          message: 'Received invalid GPS coordinates from device.',
        );
      }

      return DeviceLocation(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
        isMocked: position.isMocked,
        capturedAt: position.timestamp,
      );
    } on LocationException {
      rethrow;
    } catch (e) {
      throw LocationException(
        code: 'location-fetch-failed',
        message: 'Could not determine your GPS location. Please try again.',
        cause: e,
      );
    }
  }
}
