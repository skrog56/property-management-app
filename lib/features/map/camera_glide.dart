import 'dart:math' as math;

import 'package:flutter/animation.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// Where the map looks: its centre and how far in.
typedef View = ({LatLng center, double zoom});

/// How sharply a flight zooms out to travel: van Wijk and Nuij's ρ, at the
/// value d3 uses.
const _rho = 1.4;

/// The way from one view to another that zooms out as it sets off and back
/// in as it arrives, so a long way is crossed high up rather than smeared
/// across the screen. This is van Wijk and Nuij's smooth zoom (2003), as
/// d3's `interpolateZoom` has it, worked in the projection at zoom 0.
class FlightPath {
  /// From [from] to [to] on a map [extent] pixels across its longer side.
  factory FlightPath(
    View from,
    View to, {
    required Crs crs,
    required double extent,
  }) {
    final p0 = crs.latLngToOffset(from.center, 0);
    final p1 = crs.latLngToOffset(to.center, 0);
    final w0 = extent / math.pow(2, from.zoom);
    final w1 = extent / math.pow(2, to.zoom);
    final delta = p1 - p0;
    final d2 = delta.distanceSquared;

    if (d2 < 1e-12) {
      final s = math.log(w1 / w0) / _rho;
      return FlightPath._(
        from,
        to,
        s.abs(),
        (t) => (p0 + delta * t, w0 * math.exp(_rho * t * s)),
        crs,
        extent,
      );
    }

    final d1 = math.sqrt(d2);
    const rho2 = _rho * _rho, rho4 = rho2 * rho2;
    final b0 = (w1 * w1 - w0 * w0 + rho4 * d2) / (2 * w0 * rho2 * d1);
    final b1 = (w1 * w1 - w0 * w0 - rho4 * d2) / (2 * w1 * rho2 * d1);
    final r0 = math.log(math.sqrt(b0 * b0 + 1) - b0);
    final r1 = math.log(math.sqrt(b1 * b1 + 1) - b1);
    final s = (r1 - r0) / _rho;
    final coshR0 = _cosh(r0);
    return FlightPath._(
      from,
      to,
      s.abs(),
      (t) {
        final r = _rho * t * s + r0;
        final u = w0 / (rho2 * d1) * (coshR0 * _tanh(r) - _sinh(r0));
        return (p0 + delta * u, w0 * coshR0 / _cosh(r));
      },
      crs,
      extent,
    );
  }

  FlightPath._(
    this.from,
    this.to,
    this.length,
    this._at,
    this._crs,
    this._extent,
  );

  final View from;
  final View to;

  /// How far it is, in van Wijk and Nuij's units, which set how long it
  /// takes.
  final double length;

  final (Offset, double) Function(double t) _at;
  final Crs _crs;
  final double _extent;

  /// Where it is at [t], from 0 at [from] to 1 at [to].
  View at(double t) {
    if (t <= 0) return from;
    if (t >= 1) return to;
    final (point, width) = _at(t);
    return (
      center: _crs.offsetToLatLng(point, 0),
      zoom: math.log(_extent / width) / math.ln2,
    );
  }

  /// As d3 times it, kept brisk: a long flight still lands in under a
  /// second.
  Duration get duration => Duration(
    milliseconds: (length * 1000 * _rho / math.sqrt2).clamp(250, 800).round(),
  );
}

double _cosh(double x) => (math.exp(x) + math.exp(-x)) / 2;
double _sinh(double x) => (math.exp(x) - math.exp(-x)) / 2;
double _tanh(double x) {
  final e = math.exp(2 * x);
  return e.isInfinite ? 1 : (e - 1) / (e + 1);
}

/// Moves [controller]'s camera along a [FlightPath] rather than cutting to
/// where it is going. Anything else moving the map stops it.
class CameraGlide {
  CameraGlide(this.controller, TickerProvider vsync)
    : _ticker = AnimationController(vsync: vsync) {
    _ticker.addListener(_step);
  }

  final MapController controller;
  final AnimationController _ticker;
  FlightPath? _path;

  /// Where the camera is going, or is, if it isn't going anywhere.
  View get heading =>
      _path?.to ??
      (center: controller.camera.center, zoom: controller.camera.zoom);

  /// Goes to [center] at [zoom]: at once when [instant], as when the
  /// platform asks for less motion, or in [duration] rather than the
  /// path's own.
  void to(
    LatLng center,
    double zoom, {
    bool instant = false,
    Duration? duration,
  }) {
    stop();
    final camera = controller.camera;
    if (instant) {
      controller.move(center, zoom);
      return;
    }
    final path = FlightPath(
      (center: camera.center, zoom: camera.zoom),
      (center: center, zoom: zoom),
      crs: camera.crs,
      extent: math.max(camera.size.width, camera.size.height),
    );
    _path = path;
    _ticker
      ..duration = duration ?? path.duration
      ..forward(from: 0);
  }

  /// Goes to where [fit] puts the camera.
  void fit(CameraFit fit, {bool instant = false}) {
    final target = fit.fit(controller.camera);
    to(target.center, target.zoom, instant: instant);
  }

  void stop() {
    _ticker.stop();
    _path = null;
  }

  void _step() {
    final path = _path;
    if (path == null) return;
    final view = path.at(Curves.easeInOutCubic.transform(_ticker.value));
    controller.move(view.center, view.zoom);
    if (_ticker.isCompleted) _path = null;
  }

  void dispose() => _ticker.dispose();
}
