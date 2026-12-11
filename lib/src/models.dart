import 'package:latlong2/latlong.dart';

/// How someone is getting there - changes which roads/paths GeoService.route
/// follows and how long it says the trip will take. Kept as a plain enum
/// here (no labels/icons) since those are an app's own UI choice; see
/// GeoService's own _geoapifyMode/_osrmProfile for how each value maps to
/// the actual routing provider's own mode names.
enum GeoTravelMode { drive, walk, cycle }

/// A place on the map with a name people recognise.
class GeoPlace {
  final double lat, lng;
  final String name;
  const GeoPlace(this.lat, this.lng, this.name);
  LatLng get point => LatLng(lat, lng);
  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng, 'name': name};

  /// From a map with lat, lng (or lon) and name; null when the numbers are missing.
  static GeoPlace? fromMap(Object? m) {
    if (m is! Map) return null;
    final lat = m['lat'], lng = m['lng'] ?? m['lon'];
    if (lat is! num || lng is! num) return null;
    return GeoPlace(lat.toDouble(), lng.toDouble(), '${m['name'] ?? ''}');
  }

  @override
  String toString() => '$name ($lat, $lng)';
}

/// One instruction on the way ("Turn left onto Main Road"), at the point where it happens.
class GeoStep {
  /// The router's own words (English).
  final String text;
  final double metres;
  final LatLng at;

  /// What to do, e.g. Left, SlightRight, RoundaboutEnter, Continue, Destination (Valhalla names, as Geoapify sends them).
  /// Used to say the turn in other languages. Empty when the router did not say.
  final String type;

  /// The street to turn into, when known.
  final String street;

  /// Roundabout exit number (1 = first exit), when known.
  final int? exit;

  const GeoStep(this.text, this.metres, this.at, {this.type = '', this.street = '', this.exit});
}

/// A road route: the line to draw, its length and time, and (when asked for) the turns.
class GeoRoute {
  final List<LatLng> line;
  final double km, minutes;
  final List<GeoStep> steps;
  const GeoRoute(this.line, this.km, this.minutes, this.steps);
}
