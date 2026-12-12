import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'geo_service.dart';
import 'models.dart';
import 'voice.dart';
import 'widgets.dart';

/// In-app turn-by-turn, so people never leave your app for another maps app.
/// Follows the phone's GPS, draws the road to [to], shows the next turn, and finds a new road when the driver leaves it.
class TurnByTurnScreen extends StatefulWidget {
  final LatLng to;
  final String toName;
  /// e.g. "Pickup", "Drop-off", "Collect", "Deliver".
  final String purpose;
  /// The colour of the top banner (your brand colour).
  final Color color;

  /// Language for the shown and spoken directions: 'en', 'af' or 'xh'.
  final String language;

  /// Speak the turns, the time left (30, 20, 15, 10, 5, 2 minutes) and the arrival.
  final bool voice;

  const TurnByTurnScreen({
    super.key,
    required this.to,
    required this.toName,
    required this.purpose,
    this.color = const Color(0xFF0D5F5B),
    this.language = 'en',
    this.voice = true,
  });

  @override
  State<TurnByTurnScreen> createState() => _TurnByTurnScreenState();
}

class _TurnByTurnScreenState extends State<TurnByTurnScreen> {
  final map = MapController();
  StreamSubscription<Position>? _sub;
  LatLng? me;
  double heading = 0;
  GeoRoute? road;
  int stepIndex = 0;
  bool follow = true, routing = false;
  DateTime routedAt = DateTime.fromMillisecondsSinceEpoch(0);
  String? problem;

  // What has been said already, so nothing is repeated (survives the route being refreshed).
  final _said = <String>{};
  int? _lastMinutes;
  DateTime _reroutedSaid = DateTime.fromMillisecondsSinceEpoch(0);
  static const _minuteMarks = [30, 20, 15, 10, 5, 2];

  String get _lang => widget.language;

  void _say(String text, String english) {
    if (widget.voice) GeoVoice.say(text, lang: _lang, english: english);
  }

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable().catchError((_) {});
    _start();
  }

  @override
  void dispose() {
    GeoVoice.stop();
    _sub?.cancel();
    WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  Future<void> _start() async {
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      setState(() => problem = 'Allow location for Ilapha to navigate.');
      return;
    }
    _sub = Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.bestForNavigation, distanceFilter: 5))
        .listen(_onFix, onError: (_) => setState(() => problem = 'No GPS signal.'));
  }

  void _onFix(Position p) {
    final here = LatLng(p.latitude, p.longitude);
    setState(() {
      me = here;
      if (p.heading > 0) heading = p.heading;
      problem = null;
    });
    if (follow) {
      try {
        map.move(here, map.camera.zoom < 15 ? 17 : map.camera.zoom);
      } catch (_) {}
    }
    // A new road when there is none, when the driver is 60 m off it, or every 2 minutes (traffic, closures).
    final off = road == null ? double.infinity : GeoService.offRoute(here, road!.line);
    if (road != null && off > 60 && !routing && DateTime.now().difference(_reroutedSaid).inSeconds > 45) {
      _reroutedSaid = DateTime.now();
      _say(GeoSay.newRoute(_lang), GeoSay.newRoute('en'));
    }
    if (road == null || off > 60 || DateTime.now().difference(routedAt).inMinutes >= 2) _route(here);
    _advanceStep(here);
    _speak(here);
  }

  /// Says the next turn once ahead of it ("In 300 metres, turn left") and once at it ("Turn left"),
  /// the time left at 30, 20, 15, 10, 5 and 2 minutes, and the arrival.
  void _speak(LatLng here) {
    final r = road;
    if (r == null) return;
    final left = GeoService.metresBetween(here, widget.to);
    if (left < 40) {
      if (_said.add('arrived')) _say(GeoSay.arrived(widget.toName, _lang), GeoSay.arrived(widget.toName, 'en'));
      return;
    }
    final roadLeft = GeoService.remainingMetres(here, r.line);
    final mins = (r.minutes * roadLeft / (r.km * 1000 + 1)).ceil();
    if (_said.add('start')) {
      _lastMinutes = mins;
      _say(GeoSay.start(widget.toName, roadLeft, mins, _lang), GeoSay.start(widget.toName, roadLeft, mins, 'en'));
      return;
    }
    // Time left: each mark once, when it is passed.
    final mark = _minuteMarks.where((m) => mins <= m && (_lastMinutes ?? 999) > m).fold<int?>(null, (a, m) => a == null || m < a ? m : a);
    _lastMinutes = mins;
    if (mark != null && _said.add('min$mark')) {
      _say(GeoSay.minutesLeft(mark, _lang), GeoSay.minutesLeft(mark, 'en'));
      return;
    }
    if (stepIndex >= r.steps.length) return;
    final next = r.steps[stepIndex];
    final d = GeoService.metresBetween(here, next.at);
    final key = '${next.at.latitude.toStringAsFixed(4)},${next.at.longitude.toStringAsFixed(4)}';
    if (d <= 45) {
      if (_said.add('$key-now')) _say(GeoSay.step(next, _lang), GeoSay.step(next, 'en'));
    } else if (d <= 350 && d > 120) {
      if (_said.add('$key-ahead')) _say(GeoSay.stepAhead(next, d, _lang), GeoSay.stepAhead(next, d, 'en'));
    }
  }

  Future<void> _route(LatLng from) async {
    if (routing) return;
    routing = true;
    final r = await GeoService.route(from, widget.to, steps: true);
    routing = false;
    if (!mounted) return;
    setState(() {
      routedAt = DateTime.now();
      if (r != null) {
        road = r;
        stepIndex = r.steps.length > 1 ? 1 : 0; // step 0 is "head off"
      } else {
        problem = 'Could not find the road right now. Keep going; it tries again.';
      }
    });
  }

  /// Move on to the next instruction once the driver has passed the current turn.
  void _advanceStep(LatLng here) {
    final steps = road?.steps ?? const [];
    while (stepIndex < steps.length - 1 && GeoService.metresBetween(here, steps[stepIndex].at) < 25) {
      stepIndex++;
    }
  }

  // Zoom buttons, added 2026-12-12 at a project owner's direct ask ("To be
  // able to Zoom") - this screen had none at all before, unlike the
  // Get-Directions popup's own embedded map. Also drops out of follow mode
  // (same as panning the map by hand would), since `_onFix` otherwise snaps
  // the zoom back up to 17 on the very next GPS fix whenever it's below 15
  // while following - without this, a zoom-out tap would have silently
  // undone itself within a few seconds. The existing "Recentre" button
  // (already shown whenever follow is false) is the way back to both
  // following and that default close-in zoom.
  void _zoomIn() {
    setState(() => follow = false);
    map.move(map.camera.center, map.camera.zoom + 1);
  }

  void _zoomOut() {
    setState(() => follow = false);
    map.move(map.camera.center, map.camera.zoom - 1);
  }

  @override
  Widget build(BuildContext context) {
    final steps = road?.steps ?? const <GeoStep>[];
    final next = stepIndex < steps.length ? steps[stepIndex] : null;
    final toNext = (me != null && next != null) ? GeoService.metresBetween(me!, next.at) : null;
    final left = me == null ? null : GeoService.metresBetween(me!, widget.to);
    final arrived = left != null && left < 40;
    // Road still ahead, and the time for it at the router's speed.
    final roadLeft = road == null || me == null ? left : GeoService.remainingMetres(me!, road!.line);
    final minsLeft = road == null || roadLeft == null ? null : (road!.minutes * roadLeft / (road!.km * 1000 + 1)).ceil().clamp(1, 600);
    return Scaffold(
      body: Stack(children: [
        FlutterMap(
          mapController: map,
          options: MapOptions(
            initialCenter: widget.to,
            initialZoom: 16,
            onPositionChanged: (_, byUser) {
              if (byUser && follow) setState(() => follow = false); // the driver looks around; stop following until "Recentre"
            },
          ),
          children: [
            const GeoTileLayer(),
            if (road != null) PolylineLayer(polylines: [Polyline(points: road!.line, strokeWidth: 7, color: const Color(0xFF1A73E8))]),
            MarkerLayer(markers: [
              Marker(point: widget.to, width: 44, height: 44, alignment: Alignment.topCenter, child: const Icon(Icons.place, color: Colors.red, size: 44)),
              if (me != null)
                Marker(
                  point: me!,
                  width: 40,
                  height: 40,
                  child: Transform.rotate(
                    angle: heading * 3.14159265 / 180,
                    child: Icon(Icons.navigation, color: widget.color, size: 40),
                  ),
                ),
            ]),
            const GeoAttribution(),
          ],
        ),
        // Zoom controls, centred on the right edge so they sit clear of the
        // full-width instruction banner above and the summary card below.
        Positioned(
          top: 0,
          bottom: 0,
          right: 12,
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _zoomButton(Icons.add, _zoomIn),
                const SizedBox(height: 4),
                _zoomButton(Icons.remove, _zoomOut),
              ],
            ),
          ),
        ),
        // Next turn, at the top.
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Material(
              color: widget.color,
              borderRadius: BorderRadius.circular(14),
              elevation: 4,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Icon(_icon(next), color: Colors.white, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      if (toNext != null && !arrived)
                        Text(GeoService.distance(toNext), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
                      Text(
                        arrived ? GeoSay.arrived(widget.toName, _lang) : problem ?? (next == null ? 'Finding the road…' : GeoSay.step(next, _lang)),
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600),
                      ),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
        ),
        // Distance and time left, and the buttons, at the bottom.
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Material(
                borderRadius: BorderRadius.circular(14),
                elevation: 4,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text('${widget.purpose}: ${widget.toName}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text(roadLeft == null ? 'Waiting for GPS…' : '${GeoService.distance(roadLeft)}${minsLeft == null ? '' : ' · about $minsLeft min'}'),
                      ]),
                    ),
                    if (widget.voice)
                      IconButton(
                        tooltip: GeoVoice.muted ? 'Voice off' : 'Voice on',
                        icon: Icon(GeoVoice.muted ? Icons.volume_off : Icons.volume_up),
                        onPressed: () {
                          setState(() => GeoVoice.muted = !GeoVoice.muted);
                          // Speaking right after a tap also unlocks speech on iPhone browsers.
                          if (GeoVoice.muted) {
                            GeoVoice.stop();
                          } else {
                            GeoVoice.say(GeoSay.voiceOn(_lang), lang: _lang, english: GeoSay.voiceOn('en'));
                          }
                        },
                      ),
                    if (!follow)
                      IconButton(
                        tooltip: 'Recentre',
                        icon: const Icon(Icons.my_location),
                        onPressed: () {
                          setState(() => follow = true);
                          if (me != null) map.move(me!, 17);
                        },
                      ),
                    FilledButton(onPressed: () => Navigator.of(context).pop(), child: Text(arrived ? 'Done' : 'Close')),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _zoomButton(IconData icon, VoidCallback onTap) {
    return Material(
      elevation: 2,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
          child: Icon(icon, size: 18),
        ),
      ),
    );
  }

  IconData _icon(GeoStep? step) {
    final t = step?.type ?? '';
    if (t.isNotEmpty) {
      if (t.startsWith('Destination')) return Icons.flag;
      if (t.startsWith('Roundabout')) return Icons.roundabout_left;
      if (t.startsWith('Uturn')) return Icons.u_turn_left;
      if (t == 'SlightLeft' || t == 'StayLeft') return Icons.turn_slight_left;
      if (t == 'SlightRight' || t == 'StayRight') return Icons.turn_slight_right;
      if (t.contains('Left')) return Icons.turn_left;
      if (t.contains('Right')) return Icons.turn_right;
      return Icons.straight;
    }
    final text = (step?.text ?? '').toLowerCase();
    if (text.contains('arrived')) return Icons.flag;
    if (text.contains('roundabout')) return Icons.roundabout_left;
    if (text.contains('u-turn') || text.contains('uturn')) return Icons.u_turn_left;
    if (text.contains('left')) return text.contains('slight') ? Icons.turn_slight_left : Icons.turn_left;
    if (text.contains('right')) return text.contains('slight') ? Icons.turn_slight_right : Icons.turn_right;
    return Icons.straight;
  }
}