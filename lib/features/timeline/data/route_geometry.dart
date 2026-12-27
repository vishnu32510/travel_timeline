import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Result of interpolating a polyline at progress `t` in `[0, 1]`.
class RouteHeadSample {
  final List<LatLng> visiblePoints;
  final LatLng headPosition;
  final double headingRadians;

  const RouteHeadSample({
    required this.visiblePoints,
    required this.headPosition,
    required this.headingRadians,
  });
}

class RouteGeometry {
  RouteGeometry._();

  static const double _earthRadiusKm = 6371.0088;

  /// Great-circle distance in kilometers between two coordinates.
  static double haversineKm(LatLng a, LatLng b) {
    final dLat = _degToRad(b.latitude - a.latitude);
    final dLng = _degToRad(b.longitude - a.longitude);
    final lat1 = _degToRad(a.latitude);
    final lat2 = _degToRad(b.latitude);

    final sinLat = math.sin(dLat / 2);
    final sinLng = math.sin(dLng / 2);
    final h =
        sinLat * sinLat + math.cos(lat1) * math.cos(lat2) * sinLng * sinLng;
    final c = 2 * math.atan2(math.sqrt(h), math.sqrt(math.max(0.0, 1 - h)));
    return _earthRadiusKm * c;
  }

  /// Generates a smooth curved arc between [start] and [end] for flight routes.
  ///
  /// Uses spherical slerp for authentic great-circle arcs (avoiding map-wrap
  /// explosions by clamping long cross-Pacific spans cleanly).
  static List<LatLng> generateFlightArc(
    LatLng start,
    LatLng end, {
    int steps = 36,
  }) {
    final distKm = haversineKm(start, end);
    if (distKm < 1.0) return [start, end];

    // Check if great circle crosses the antimeridian (|dLng| > 180).
    // For Mercator/FlutterMap polylines, crossing ±180 draws a horizontal line
    // across the entire world, so for trans-Pacific flights we interpolate in
    // map space with a graceful parabolic lift instead.
    final rawDLng = (end.longitude - start.longitude).abs();
    if (rawDLng > 170) {
      final pts = <LatLng>[];
      final arcLift = math.min(14.0, rawDLng * 0.06);
      for (int i = 0; i <= steps; i++) {
        final t = i / steps;
        final lat =
            start.latitude +
            (end.latitude - start.latitude) * t +
            math.sin(t * math.pi) * arcLift;
        final lng = start.longitude + (end.longitude - start.longitude) * t;
        pts.add(LatLng(lat.clamp(-85.0, 85.0), lng.clamp(-180.0, 180.0)));
      }
      return pts;
    }

    final lat1 = _degToRad(start.latitude);
    final lng1 = _degToRad(start.longitude);
    final lat2 = _degToRad(end.latitude);
    final lng2 = _degToRad(end.longitude);

    final x1 = math.cos(lat1) * math.cos(lng1);
    final y1 = math.cos(lat1) * math.sin(lng1);
    final z1 = math.sin(lat1);

    final x2 = math.cos(lat2) * math.cos(lng2);
    final y2 = math.cos(lat2) * math.sin(lng2);
    final z2 = math.sin(lat2);

    final dot = (x1 * x2 + y1 * y2 + z1 * z2).clamp(-1.0, 1.0);
    final omega = math.acos(dot);

    if (omega.abs() < 1e-6) return [start, end];

    final sinOmega = math.sin(omega);
    final pts = <LatLng>[];
    for (int i = 0; i <= steps; i++) {
      final t = i / steps;
      final a = math.sin((1 - t) * omega) / sinOmega;
      final b = math.sin(t * omega) / sinOmega;
      final x = a * x1 + b * x2;
      final y = a * y1 + b * y2;
      final z = a * z1 + b * z2;

      final lat = math.atan2(z, math.sqrt(x * x + y * y));
      final lng = math.atan2(y, x);
      pts.add(
        LatLng(
          _radToDeg(lat).clamp(-85.0, 85.0),
          _radToDeg(lng).clamp(-180.0, 180.0),
        ),
      );
    }
    return pts;
  }

  /// Downsamples dense GPS breadcrumb polylines while preserving shape.
  static List<LatLng> simplifyPath(List<LatLng> points, {int maxPoints = 48}) {
    if (points.length <= maxPoints) return points;
    final out = <LatLng>[points.first];
    final step = (points.length - 1) / (maxPoints - 1);
    for (int i = 1; i < maxPoints - 1; i++) {
      out.add(points[(i * step).round()]);
    }
    out.add(points.last);
    return out;
  }

  /// Samples the polyline at normalized progress [t] in `[0.0, 1.0]`.
  static RouteHeadSample sampleAtProgress(List<LatLng> points, double t) {
    if (points.isEmpty) {
      return const RouteHeadSample(
        visiblePoints: [],
        headPosition: LatLng(0, 0),
        headingRadians: 0,
      );
    }
    if (points.length == 1) {
      return RouteHeadSample(
        visiblePoints: [points.first],
        headPosition: points.first,
        headingRadians: 0,
      );
    }

    final clamped = t.clamp(0.0, 1.0);
    if (clamped <= 0.0) {
      return RouteHeadSample(
        visiblePoints: [points.first],
        headPosition: points.first,
        headingRadians: screenBearingRadians(points[0], points[1]),
      );
    }
    if (clamped >= 1.0) {
      return RouteHeadSample(
        visiblePoints: points,
        headPosition: points.last,
        headingRadians: screenBearingRadians(
          points[points.length - 2],
          points.last,
        ),
      );
    }

    final segLengths = <double>[];
    double total = 0;
    for (int i = 0; i < points.length - 1; i++) {
      final d = _planarDist(points[i], points[i + 1]);
      segLengths.add(d);
      total += d;
    }

    if (total <= 1e-9) {
      return RouteHeadSample(
        visiblePoints: [points.first, points.last],
        headPosition: points.last,
        headingRadians: 0,
      );
    }

    final target = total * clamped;
    double acc = 0;
    final visible = <LatLng>[points.first];

    for (int i = 0; i < segLengths.length; i++) {
      final segLen = segLengths[i];
      if (acc + segLen >= target) {
        final localT = segLen > 0 ? (target - acc) / segLen : 0.0;
        final a = points[i];
        final b = points[i + 1];
        final head = LatLng(
          a.latitude + (b.latitude - a.latitude) * localT,
          a.longitude + (b.longitude - a.longitude) * localT,
        );
        visible.add(head);
        return RouteHeadSample(
          visiblePoints: visible,
          headPosition: head,
          headingRadians: screenBearingRadians(a, b),
        );
      }
      acc += segLen;
      visible.add(points[i + 1]);
    }

    return RouteHeadSample(
      visiblePoints: points,
      headPosition: points.last,
      headingRadians: screenBearingRadians(
        points[points.length - 2],
        points.last,
      ),
    );
  }

  /// Screen-space angle (0 = pointing North/Up, clockwise positive) for rotating
  /// `Icons.flight_rounded` along the flight heading.
  static double screenBearingRadians(LatLng from, LatLng to) {
    final dx = to.longitude - from.longitude;
    final dy = to.latitude - from.latitude;
    if (dx.abs() < 1e-9 && dy.abs() < 1e-9) return 0;
    // atan2(dx, dy) gives 0 when pointing North (+lat), pi/2 when East (+lng).
    return math.atan2(dx, dy);
  }

  static double _planarDist(LatLng a, LatLng b) {
    final dx = b.longitude - a.longitude;
    final dy = b.latitude - a.latitude;
    return math.sqrt(dx * dx + dy * dy);
  }

  static double _degToRad(double deg) => deg * math.pi / 180.0;
  static double _radToDeg(double rad) => rad * 180.0 / math.pi;
}
