# efunda_maps

One map for all eFundaSA apps (Ilapha, CatholicSA, ...): Geoapify map pictures, road routes, place search and
in-app turn-by-turn, on web (also iPhone home-screen apps), Android, iOS, Windows, macOS and Linux.

## Use it in an app

1. `pubspec.yaml` of the app:
   ```yaml
   dependencies:
     efunda_maps:
       path: C:/eFundaSA/packages/efunda_maps
   ```
   (Later, when it lives on GitHub: `git: { url: https://github.com/<you>/efunda_maps.git }`.)
2. `main.dart`, before `runApp`:
   ```dart
   GeoMaps.configure(apiKey: const String.fromEnvironment('GEOAPIFY_KEY'), userAgent: 'za.co.myapp');
   ```
3. Build or run with the key: `flutter run --dart-define=GEOAPIFY_KEY=...` (same for `flutter build web`).
   Without a key it falls back to the free OpenStreetMap services: fine for development, not allowed for live traffic.

## What is in it

| Need | Use |
|---|---|
| Map pictures in your own `FlutterMap` | `const GeoTileLayer()` instead of `TileLayer`, and `const GeoAttribution()` as the last child |
| A ready map with pins and a road | `GeoMap(pins: [GeoPin(point, 'Church')], route: line, height: 240)` |
| Road route (line, km, minutes, turns) | `await GeoService.route(from, to, steps: true)` |
| Find a place by name | `await GeoService.search('Shoprite Vredenburg', near: here)` |
| Address at a point | `await GeoService.addressAt(point)` |
| Turn-by-turn screen | `Navigator.push(..., TurnByTurnScreen(to: point, toName: 'St Mary', purpose: 'Church'))` |
| Route lines in Firestore | `encodePolyline(points)` / `decodePolyline(text)` |
| Distances | `GeoMath.metresBetween`, `GeoMath.distance(m)` → "4.2 km" |

## Keys

Make one Geoapify key per app (Geoapify dashboard → your project → API keys) and, for web, limit each key to
its website address (allowed origins) so nobody else can use it. The free plan gives 3,000 credits a day:
4 map tiles = 1 credit; a route, a search or an address = 1 credit each.

The Geoapify name must stay visible on the map on the free plan (GeoAttribution does that).

## Spoken directions

`TurnByTurnScreen(..., language: 'af', voice: true)` speaks the next turn ("In 300 metres, turn left onto Main Road"),
the turn itself, the time left at 30, 20, 15, 10, 5 and 2 minutes ("You are 15 minutes away") and the arrival.
A speaker button switches it off and on.

- English uses Geoapify's own instruction text. Afrikaans and isiXhosa are built from the turn type and street name
  (`GeoSay`), because the router only gives English. Have first-language speakers check that wording.
- `GeoVoice` uses the device's own speech (flutter_tts): web, Android, iOS and Windows. If the device has no voice
  for the language (isiXhosa voices are rare), it speaks the English words instead; the screen still shows the
  chosen language.
- iPhone browsers only allow speech after a tap: tap the speaker button once if it stays quiet.
- Android apps must add this to `AndroidManifest.xml` (inside `<manifest>`):
  `<queries><intent><action android:name="android.intent.action.TTS_SERVICE" /></intent></queries>`

## Live tracking

`GeoLiveMap(vehicle: position, heading: degrees, pins: [...], route: line, trail: points)` follows something that
moves: a car coming to you, a parcel on its way. The map is built once; the vehicle glides between positions
(`GeoMovingMarker`) and turns with its heading, the camera fits everything at the start and a button follows the
vehicle. Feed it any position stream from your own app's data; the package stores nothing.
