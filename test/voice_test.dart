import 'package:efunda_maps/efunda_maps.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  const at = LatLng(-32.9, 17.99);
  test('English uses the router words', () {
    const s = GeoStep('Turn left onto Main Road.', 120, at, type: 'Left', street: 'Main Road');
    expect(GeoSay.step(s, 'en'), 'Turn left onto Main Road.');
    expect(GeoSay.stepAhead(s, 312, 'en'), 'In 300 metres, turn left onto Main Road.');
  });

  test('Afrikaans and isiXhosa are built from the turn type', () {
    const s = GeoStep('Turn right onto Voortrekker Road.', 80, at, type: 'Right', street: 'Voortrekker Road');
    expect(GeoSay.step(s, 'af'), 'Draai regs na Voortrekker Road');
    expect(GeoSay.step(s, 'xh'), 'Jika ngasekunene uye ku-Voortrekker Road');
    const r = GeoStep('Enter the roundabout and take the 2nd exit.', 50, at, type: 'RoundaboutEnter', exit: 2);
    expect(GeoSay.step(r, 'af'), 'By die sirkel, neem die tweede afrit');
    expect(GeoSay.minutesLeft(15, 'en'), 'You are 15 minutes away.');
    expect(GeoSay.distance(1340, 'af'), '1,3 kilometer');
  });

  test('unknown turn types fall back to the router words', () {
    const s = GeoStep('Take the ferry.', 10, at, type: 'FerryEnter');
    expect(GeoSay.step(s, 'af'), 'Take the ferry.');
  });
}
