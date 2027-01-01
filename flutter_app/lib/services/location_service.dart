import 'dart:async';
import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import '../models/models.dart';

/// Preset neighborhood coordinates used for manual location fallback when GPS
/// permission is denied or when a customer wants to browse another colony.
///
/// For Google Play Store compliance:
/// - Requests ONLY foreground location (`ACCESS_COARSE_LOCATION` /
///   `ACCESS_FINE_LOCATION`) via the `geolocator` plugin.
/// - Never requests `ACCESS_BACKGROUND_LOCATION`.
/// - Always show the in-app explanation dialog before calling
///   [fetchCurrentForegroundLocation] and keep manual selection available.
class NeighborhoodPreset {
  const NeighborhoodPreset({
    required this.label,
    required this.latitude,
    required this.longitude,
  });

  final String label;
  final double latitude;
  final double longitude;
}

enum ForegroundLocationStatus {
  granted,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  failed,
}

class ForegroundLocationResult {
  const ForegroundLocationResult({
    required this.status,
    this.location,
    this.message,
  });

  final ForegroundLocationStatus status;
  final UserLocation? location;
  final String? message;

  bool get permissionGranted => status == ForegroundLocationStatus.granted;
}

class LocationService {
  static const Duration _gpsTimeout = Duration(seconds: 25);
  static const Duration _addressLookupTimeout = Duration(seconds: 12);

  static const List<NeighborhoodPreset> presets = [
    NeighborhoodPreset(
      label: 'Indiranagar, 4th Block',
      latitude: 12.9719,
      longitude: 77.6412,
    ),
    NeighborhoodPreset(
      label: 'Koramangala, 4th Block',
      latitude: 12.9352,
      longitude: 77.6245,
    ),
    NeighborhoodPreset(
      label: 'Jayanagar, 3rd Block',
      latitude: 12.9299,
      longitude: 77.5838,
    ),
    NeighborhoodPreset(
      label: 'HSR Layout, Sector 2',
      latitude: 12.9116,
      longitude: 77.6474,
    ),
  ];

  /// Checks whether foreground location permission is currently granted.
  static Future<bool> hasForegroundPermission() async {
    try {
      final permission = await Geolocator.checkPermission();
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  /// Fetches a real one-shot foreground GPS position using `geolocator`.
  ///
  /// Handles disabled GPS services, denied permissions, permanently denied
  /// permissions, and timeouts without crashing or tracking in background.
  static Future<ForegroundLocationResult> fetchCurrentForegroundLocation({
    String defaultLabel = 'Current GPS location',
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const ForegroundLocationResult(
          status: ForegroundLocationStatus.serviceDisabled,
          message:
              'Turn on device location (GPS) or drag the map pin manually.',
        );
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied) {
        return const ForegroundLocationResult(
          status: ForegroundLocationStatus.permissionDenied,
          message:
              'Location permission denied. Drag the pin on the map or pick an area manually.',
        );
      }

      if (permission == LocationPermission.deniedForever) {
        return const ForegroundLocationResult(
          status: ForegroundLocationStatus.permissionDeniedForever,
          message:
              'Location permission is disabled in app settings. Drag the map pin or enable it in Settings.',
        );
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: _gpsTimeout,
        ),
      );

      return ForegroundLocationResult(
        status: ForegroundLocationStatus.granted,
        location: UserLocation(
          areaColony: defaultLabel,
          latitude: position.latitude,
          longitude: position.longitude,
          source: LocationSource.gps,
          accuracyMeters: position.accuracy,
        ),
      );
    } on TimeoutException {
      return const ForegroundLocationResult(
        status: ForegroundLocationStatus.failed,
        message:
            'GPS is taking too long. Make sure Location is on, allow precise location, and try again near a window or outdoors. You can also move the map pin.',
      );
    } on LocationServiceDisabledException {
      return const ForegroundLocationResult(
        status: ForegroundLocationStatus.serviceDisabled,
        message: 'Turn on Location in your phone settings, then try GPS again.',
      );
    } on PermissionDeniedException {
      return const ForegroundLocationResult(
        status: ForegroundLocationStatus.permissionDenied,
        message:
            'Location permission is denied. Allow location access for Purchoony in app settings, or move the map pin manually.',
      );
    } on Exception catch (error) {
      return ForegroundLocationResult(
        status: ForegroundLocationStatus.failed,
        message:
            'GPS failed: $error. Check that Location is enabled and Purchoony has location permission, or move the map pin manually.',
      );
    }
  }

  /// Finds a readable nearby area for a selected coordinate using OSM Nominatim.
  static Future<String> reverseGeocode({
    required double latitude,
    required double longitude,
  }) async {
    final uri = Uri.https(
      'nominatim.openstreetmap.org',
      '/reverse',
      {
        'format': 'jsonv2',
        'lat': latitude.toString(),
        'lon': longitude.toString(),
        'zoom': '18',
        'addressdetails': '1',
      },
    );
    final response = await http.get(
      uri,
      headers: const {
        'User-Agent': 'Purchoony/1.0',
        'Accept-Language': 'en',
      },
    ).timeout(_addressLookupTimeout);

    if (response.statusCode != 200) {
      throw Exception(
        'Address service returned HTTP ${response.statusCode}.',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Address service returned invalid data.');
    }

    final address = decoded['address'];
    if (address is Map<String, dynamic>) {
      String? firstValue(List<String> keys) {
        for (final key in keys) {
          final value = address[key];
          if (value is String && value.trim().isNotEmpty) {
            return value.trim();
          }
        }
        return null;
      }

      final road = [
        firstValue(['house_number']),
        firstValue(['road', 'pedestrian', 'path']),
      ].whereType<String>().join(' ');
      final locality = firstValue([
        'neighbourhood',
        'suburb',
        'quarter',
        'city_district',
      ]);
      final city = firstValue(['city', 'town', 'village', 'municipality']);
      final state = firstValue(['state']);
      final parts = <String>[];
      for (final part in [road, locality, city, state].whereType<String>()) {
        if (part.isNotEmpty && !parts.contains(part)) {
          parts.add(part);
        }
      }
      if (parts.isNotEmpty) return parts.join(', ');
    }

    final displayName = decoded['display_name'];
    if (displayName is String && displayName.trim().isNotEmpty) {
      return displayName.trim();
    }
    throw const FormatException('No address was found for this map pin.');
  }
}
