// A single "where am I" fix without Google Play Services.
//
// The Android side (MainActivity) handles the coarse-location permission and
// answers with one fix from the platform LocationManager. This wrapper only
// turns channel errors into codes the form can translate into advice, so no
// third-party location plugin — and no proprietary Play Services — is needed.

import 'package:flutter/services.dart';

/// A single coarse fix, in WGS84 degrees.
class CurrentLocation {
  const CurrentLocation({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

/// Why a fix could not be produced.
///
/// [code] mirrors the platform error code and is stable; [message] is for
/// logs. [userMessage] is the only text meant for the user.
class CurrentLocationException implements Exception {
  const CurrentLocationException(this.code, [this.message]);

  static const String serviceDisabled = 'disabled';
  static const String permissionDenied = 'denied';
  static const String permissionDeniedForever = 'deniedForever';
  static const String unavailable = 'unavailable';
  static const String timedOut = 'timeout';
  static const String busy = 'busy';

  final String code;
  final String? message;

  /// Every case here has an action the user can take, so it gets its own
  /// sentence instead of the generic "something went wrong".
  String get userMessage {
    switch (code) {
      case serviceDisabled:
        return 'Location services are turned off. Turn them on and try again.';
      case permissionDenied:
        return 'Location permission was denied.';
      case permissionDeniedForever:
        return 'Location permission is blocked. Allow it in system settings.';
      case timedOut:
        return 'No location fix arrived. Try again or enter the place manually.';
      case busy:
        return 'Still looking up your location. Try again in a moment.';
      default:
        return 'Could not determine the current location.';
    }
  }

  @override
  String toString() => message == null ? code : '$code: $message';
}

/// Thin wrapper over the `…/current_location` method channel.
class CurrentLocationService {
  const CurrentLocationService();

  static const MethodChannel _channel = MethodChannel(
    'io.github.ketandholakia.vanshvriksh/current_location',
  );

  Future<CurrentLocation> resolve() async {
    try {
      final reply = await _channel.invokeMapMethod<String, Object?>(
        'currentLocation',
      );
      final latitude = (reply?['latitude'] as num?)?.toDouble();
      final longitude = (reply?['longitude'] as num?)?.toDouble();
      if (latitude == null || longitude == null) {
        throw const CurrentLocationException(
          CurrentLocationException.unavailable,
        );
      }
      return CurrentLocation(latitude: latitude, longitude: longitude);
    } on PlatformException catch (error) {
      throw CurrentLocationException(error.code, error.message);
    } on MissingPluginException {
      // Desktop, web and tests have no native side; that is not a crash.
      throw const CurrentLocationException(
        CurrentLocationException.unavailable,
        'No location channel on this platform.',
      );
    }
  }
}
