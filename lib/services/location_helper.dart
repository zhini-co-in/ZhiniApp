import 'package:geolocator/geolocator.dart';

enum LocationFailure { serviceOff, denied, deniedForever, error }

/// Shared current-GPS helper (5 min cache, so permission popup repeat aagaadhu).
class LocationHelper {
  static Position? _cached;
  static DateTime? _at;

  /// Last failure reason (for showing a proper message in UI).
  static LocationFailure? lastFailure;

  static Future<Position?> current({
    bool forceRefresh = false,
    LocationAccuracy accuracy = LocationAccuracy.medium,
  }) async {
    lastFailure = null;

    if (!forceRefresh &&
        _cached != null &&
        _at != null &&
        DateTime.now().difference(_at!) < const Duration(minutes: 5)) {
      return _cached;
    }
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        lastFailure = LocationFailure.serviceOff;
        return null;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.deniedForever) {
        lastFailure = LocationFailure.deniedForever;
        return null;
      }
      if (perm == LocationPermission.denied) {
        lastFailure = LocationFailure.denied;
        return null;
      }
      _cached = await Geolocator.getCurrentPosition(desiredAccuracy: accuracy);
      _at = DateTime.now();
      return _cached;
    } catch (_) {
      lastFailure = LocationFailure.error;
      return null;
    }
  }

  /// Only asks permission (no GPS fix -> fast). Never throws.
  static Future<void> requestPermissionOnly() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        await Geolocator.requestPermission();
      }
    } catch (_) {}
  }

  static String messageFor(LocationFailure? f) {
    switch (f) {
      case LocationFailure.serviceOff:
        return 'Please turn on location services to continue.';
      case LocationFailure.denied:
        return 'Location permission denied.';
      case LocationFailure.deniedForever:
        return 'Location permission permanently denied. Enable it from app settings.';
      default:
        return 'Could not get your location. Please try again.';
    }
  }
}