import 'package:flutter/foundation.dart' show immutable;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

/// Where the device is, and how far out that may be.
@immutable
class Fix {
  const Fix(this.at, {required this.metres});

  final LatLng at;

  /// The radius the device is likely within.
  final double metres;
}

enum LocationProblem {
  servicesOff('Location is turned off on this device.'),
  refused('The app wasn’t allowed to know where you are.'),
  refusedForGood(
    'The app isn’t allowed to know where you are. Allow it in the '
    'device’s settings.',
  ),
  unavailable('Your location isn’t available on this device.');

  const LocationProblem(this.message);

  final String message;
}

class LocationUnavailable implements Exception {
  const LocationUnavailable(this.problem);

  final LocationProblem problem;
}

abstract interface class Locator {
  /// The device's position as it changes, asking leave first if the app
  /// hasn't had it. Fails with [LocationUnavailable].
  Stream<Fix> follow();
}

/// The device's own location services, while the app is open: never in the
/// background, and nothing kept.
class DeviceLocator implements Locator {
  @override
  Stream<Fix> follow() async* {
    await _mayLocate();
    yield* Geolocator.getPositionStream(
          locationSettings: const LocationSettings(distanceFilter: 5),
        )
        .map((p) => Fix(LatLng(p.latitude, p.longitude), metres: p.accuracy))
        .handleError(
          (Object error) => throw LocationUnavailable(switch (error) {
            LocationServiceDisabledException() => LocationProblem.servicesOff,
            PermissionDeniedException() => LocationProblem.refused,
            _ => LocationProblem.unavailable,
          }),
        );
  }

  Future<void> _mayLocate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const LocationUnavailable(LocationProblem.servicesOff);
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      switch (permission) {
        case LocationPermission.denied:
          throw const LocationUnavailable(LocationProblem.refused);
        case LocationPermission.deniedForever:
          throw const LocationUnavailable(LocationProblem.refusedForGood);
        case LocationPermission.whileInUse ||
            LocationPermission.always ||
            // A browser without the Permissions API asks when located.
            LocationPermission.unableToDetermine:
          return;
      }
    } on LocationUnavailable {
      rethrow;
    } on Object {
      // Linux without GeoClue, or a platform that has no location at all.
      throw const LocationUnavailable(LocationProblem.unavailable);
    }
  }
}
