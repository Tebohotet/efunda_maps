import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import 'widgets.dart';

/// A marker that glides from its last position to the new one instead of jumping, and turns with [heading].
/// Use it as a child of FlutterMap (it is a map layer). Feed it any position stream: a car, a parcel, a person.
class GeoMovingMarker extends StatefulWidget {
  final LatLng position;

  /// Degrees clockwise from north, or null to keep the icon upright.
  final double? heading;
  final Widget child;
  final double size;

  /// How long the glide takes; about the time between two position updates.
  final Duration duration;
  const GeoMovingMarker({
    super.key,
    required this.position,
    required this.child,
    this.heading,
    this.size = 40,
    this.duration = const Duration(seconds: 2),
  });

  @override
  State<GeoMovingMarker> createState() => _GeoMovingMarkerState();
}

class _GeoMovingMarkerState extends State<GeoMovingMarker> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: widget.duration);
  late LatLng _from = widget.position, _to = widget.position;

  @override
  void didUpdateWidget(GeoMovingMarker old) {
    super.didUpdateWidget(old);
    if (old.position == widget.position) return;
    _from = _now;
    _to = widget.position;
    // A big jump (GPS came back after a tunnel, a new trip) is not animated.
    if (const Distance().as(LengthUnit.Meter, _from, _to) > 2000) _from = _to;
    _c
      ..duration = widget.duration
      ..forward(from: 0);
  }

  LatLng get _now {
    final t = Curves.easeInOut.transform(_c.value);
    return LatLng(_from.latitude + (_to.latitude - _from.latitude) * t, _from.longitude + (_to.longitude - _from.longitude) * t);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) => MarkerLayer(markers: [
        Marker(
          point: _now,
          width: widget.size,
          height: widget.size,
          child: widget.heading == null ? widget.child : Transform.rotate(angle: widget.heading! * math.pi / 180, child: widget.child),
        ),
      ]),
    );
  }
}

/// A live map for following something that moves (a car coming to you, your parcel on its way).
/// The map is built once: the vehicle glides, the camera fits the vehicle and the pins at the start, and can
/// follow the vehicle. Pins: pickup, drop-off, shop... The trail is where it has been; the route where it will go.
class GeoLiveMap extends StatefulWidget {
  final LatLng? vehicle;
  final double? heading;
  final List<GeoPin> pins;
  final List<LatLng>? route;
  final List<LatLng>? trail;
  final double height;

  /// The moving thing's icon. A car by default.
  final Widget? vehicleIcon;
  final String? vehicleLabel;
  const GeoLiveMap({
    super.key,
    required this.vehicle,
    this.heading,
    this.pins = const [],
    this.route,
    this.trail,
    this.height = 280,
    this.vehicleIcon,
    this.vehicleLabel,
  });

  @override
  State<GeoLiveMap> createState() => _GeoLiveMapState();
}

class _GeoLiveMapState extends State<GeoLiveMap> {
  final _map = MapController();
  bool _follow = false;
  bool _ready = false;

  List<LatLng> get _points => [if (widget.vehicle != null) widget.vehicle!, for (final p in widget.pins) p.point];

  void _fit() {
    final pts = _points;
    if (pts.isEmpty) return;
    try {
      if (pts.length == 1) {
        _map.move(pts.first, 15);
      } else {
        _map.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints(pts), padding: const EdgeInsets.all(48), maxZoom: 16));
      }
    } catch (_) {}
  }

  @override
  void didUpdateWidget(GeoLiveMap old) {
    super.didUpdateWidget(old);
    final v = widget.vehicle;
    if (v == null || !_ready) return;
    try {
      if (_follow) {
        _map.move(v, _map.camera.zoom);
      } else if (!_map.camera.visibleBounds.contains(v)) {
        _fit(); // the vehicle left the screen: show everything again
      }
    } catch (_) {}
    if (old.vehicle == null) _fit();
  }

  @override
  Widget build(BuildContext context) {
    final pts = _points;
    return SizedBox(
      height: widget.height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: pts.isEmpty ? const LatLng(-30.56, 22.94) : pts.first,
              initialZoom: pts.isEmpty ? 5 : 14,
              initialCameraFit: pts.length > 1
                  ? CameraFit.bounds(bounds: LatLngBounds.fromPoints(pts), padding: const EdgeInsets.all(48), maxZoom: 16)
                  : null,
              onMapReady: () => _ready = true,
              onPositionChanged: (_, byGesture) {
                if (byGesture && _follow) setState(() => _follow = false);
              },
            ),
            children: [
              const GeoTileLayer(),
              if (widget.route != null && widget.route!.length > 1)
                PolylineLayer(polylines: [Polyline(points: widget.route!, strokeWidth: 5, color: const Color(0xFF0D5F5B))]),
              if (widget.trail != null && widget.trail!.length > 1)
                PolylineLayer(polylines: [Polyline(points: widget.trail!, strokeWidth: 4, color: Colors.blueGrey.withValues(alpha: 0.7))]),
              MarkerLayer(markers: [
                for (final p in widget.pins)
                  Marker(point: p.point, width: 120, height: 56, alignment: Alignment.topCenter, child: _PinLabel(pin: p)),
              ]),
              if (widget.vehicle != null)
                GeoMovingMarker(
                  position: widget.vehicle!,
                  heading: widget.heading,
                  size: 40,
                  child: widget.vehicleIcon ??
                      Container(
                        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: [BoxShadow(blurRadius: 4, color: Colors.black38)]),
                        padding: const EdgeInsets.all(5),
                        child: const Icon(Icons.local_taxi, color: Color(0xFF0D5F5B), size: 26),
                      ),
                ),
              const GeoAttribution(),
            ],
          ),
          if (widget.vehicle != null)
            Positioned(
              right: 8,
              bottom: 28,
              child: FloatingActionButton.small(
                heroTag: null,
                tooltip: _follow ? 'Show everything' : 'Follow',
                onPressed: () {
                  setState(() => _follow = !_follow);
                  if (_follow) {
                    try {
                      _map.move(widget.vehicle!, math.max(_map.camera.zoom, 16));
                    } catch (_) {}
                  } else {
                    _fit();
                  }
                },
                child: Icon(_follow ? Icons.zoom_out_map : Icons.navigation),
              ),
            ),
          if (widget.vehicleLabel != null && widget.vehicle != null)
            Positioned(
              left: 8,
              top: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                child: Text(widget.vehicleLabel!, style: const TextStyle(color: Colors.black87, fontWeight: FontWeight.w600)),
              ),
            ),
        ]),
      ),
    );
  }
}

class _PinLabel extends StatelessWidget {
  final GeoPin pin;
  const _PinLabel({required this.pin});
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), boxShadow: const [BoxShadow(blurRadius: 2, color: Colors.black26)]),
          child: Text(pin.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: Colors.black87, fontWeight: FontWeight.w600)),
        ),
        Icon(pin.icon, color: pin.color, size: 28),
      ]);
}
