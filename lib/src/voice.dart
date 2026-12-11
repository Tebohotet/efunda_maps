import 'package:flutter_tts/flutter_tts.dart';

import 'models.dart';

/// Spoken and shown directions in English (en), Afrikaans (af) and isiXhosa (xh).
///
/// English uses the router's own words. Afrikaans and isiXhosa are built from the turn type and street, because
/// the router only speaks English. The Afrikaans and isiXhosa wording must be checked by first-language speakers.
class GeoSay {
  GeoSay._();

  static const languages = ['en', 'af', 'xh'];

  static String _lang(String lang) => languages.contains(lang) ? lang : 'en';

  /// "300 metres", "1.2 kilometres". Rounded the way people say it.
  static String distance(double metres, String lang) {
    final l = _lang(lang);
    if (metres >= 1000) {
      final km = (metres / 1000).toStringAsFixed(metres >= 10000 ? 0 : 1);
      return switch (l) { 'af' => '${km.replaceAll('.', ',')} kilometer', 'xh' => 'iikhilomitha ezi-$km', _ => '$km kilometres' };
    }
    final m = metres < 100 ? (metres / 10).round() * 10 : (metres / 50).round() * 50;
    return switch (l) { 'af' => '$m meter', 'xh' => 'iimitha ezi-$m', _ => '$m metres' };
  }

  /// What to do at a step, e.g. "Turn left onto Main Road" / "Draai links na Main Road".
  static String step(GeoStep s, String lang) {
    final l = _lang(lang);
    if (l == 'en' && s.text.isNotEmpty) return s.text;
    final what = _what(s, l);
    if (what == null) return s.text.isNotEmpty ? s.text : _continue(l);
    if (s.street.isEmpty || s.type.startsWith('Destination') || s.type.startsWith('Roundabout')) return what;
    return switch (l) { 'af' => '$what na ${s.street}', 'xh' => '$what uye ku-${s.street}', _ => '$what onto ${s.street}' };
  }

  /// "In 300 metres, turn left onto Main Road."
  static String stepAhead(GeoStep s, double metres, String lang) {
    final l = _lang(lang);
    var what = step(s, l).trim();
    if (what.endsWith('.')) what = what.substring(0, what.length - 1);
    final lower = what.isEmpty ? what : what[0].toLowerCase() + what.substring(1);
    return switch (l) {
      'af' => 'Oor ${distance(metres, l)}, $lower.',
      'xh' => 'Emva kwe${distance(metres, l)}, $lower.',
      _ => 'In ${distance(metres, l)}, $lower.',
    };
  }

  static String start(String name, double metres, int? minutes, String lang) {
    final l = _lang(lang);
    final d = distance(metres, l);
    return switch (l) {
      'af' => 'Roete na $name. $d${minutes == null ? '' : ', omtrent $minutes minute'}.',
      'xh' => 'Indlela eya ku-$name. $d${minutes == null ? '' : ', malunga nemizuzu eli-$minutes'}.',
      _ => 'Route to $name. $d${minutes == null ? '' : ', about $minutes minutes'}.',
    };
  }

  /// "You are 15 minutes away."
  static String minutesLeft(int minutes, String lang) => switch (_lang(lang)) {
        'af' => minutes == 1 ? 'Jy is een minuut weg.' : 'Jy is $minutes minute weg.',
        'xh' => minutes == 1 ? 'Kusele umzuzu omnye.' : 'Kusele imizuzu eli-$minutes.',
        _ => minutes == 1 ? 'You are one minute away.' : 'You are $minutes minutes away.',
      };

  static String arrived(String name, String lang) => switch (_lang(lang)) {
        'af' => 'Jy het by $name aangekom.',
        'xh' => 'Ufikile e-$name.',
        _ => 'You have arrived: $name.',
      };

  static String newRoute(String lang) => switch (_lang(lang)) {
        'af' => "Soek 'n nuwe roete.",
        'xh' => 'Ndikhangela enye indlela.',
        _ => 'Finding a new route.',
      };

  static String voiceOn(String lang) => switch (_lang(lang)) {
        'af' => 'Stem-aanwysings is aan.',
        'xh' => 'Imiyalelo ngelizwi ivuliwe.',
        _ => 'Voice directions on.',
      };

  static String _continue(String l) => switch (l) { 'af' => 'Hou reguit aan', 'xh' => 'Qhubeka ngqo', _ => 'Continue straight' };

  static String _ordinal(int n, String l) {
    const af = ['eerste', 'tweede', 'derde', 'vierde', 'vyfde', 'sesde'];
    const xh = ['yokuqala', 'yesibini', 'yesithathu', 'yesine', 'yesihlanu', 'yesithandathu'];
    const en = ['first', 'second', 'third', 'fourth', 'fifth', 'sixth'];
    final i = (n - 1).clamp(0, 5);
    return switch (l) { 'af' => af[i], 'xh' => xh[i], _ => en[i] };
  }

  static String? _what(GeoStep s, String l) {
    final t = s.type;
    String pick(String en, String af, String xh) => switch (l) { 'af' => af, 'xh' => xh, _ => en };
    switch (t) {
      case 'Left':
      case 'StartLeft':
        return pick('Turn left', 'Draai links', 'Jika ngasekhohlo');
      case 'Right':
      case 'StartRight':
        return pick('Turn right', 'Draai regs', 'Jika ngasekunene');
      case 'SlightLeft':
        return pick('Bear left', 'Draai effens links', 'Jika kancinci ngasekhohlo');
      case 'SlightRight':
        return pick('Bear right', 'Draai effens regs', 'Jika kancinci ngasekunene');
      case 'SharpLeft':
        return pick('Turn sharp left', 'Draai skerp links', 'Jika kakhulu ngasekhohlo');
      case 'SharpRight':
        return pick('Turn sharp right', 'Draai skerp regs', 'Jika kakhulu ngasekunene');
      case 'UturnLeft':
      case 'UturnRight':
        return pick('Make a U-turn', "Maak 'n U-draai", 'Jika ubuyele umva');
      case 'Start':
      case 'Continue':
      case 'Becomes':
      case 'StayStraight':
      case 'RampStraight':
        return _continue(l);
      case 'StayLeft':
        return pick('Keep left', 'Hou links', 'Hlala ngasekhohlo');
      case 'StayRight':
        return pick('Keep right', 'Hou regs', 'Hlala ngasekunene');
      case 'Merge':
      case 'MergeLeft':
      case 'MergeRight':
        return pick('Merge', 'Voeg in', 'Ngena endleleni');
      case 'ExitLeft':
      case 'RampLeft':
        return pick('Take the exit on the left', 'Neem die afrit links', 'Phuma ngasekhohlo');
      case 'ExitRight':
      case 'RampRight':
        return pick('Take the exit on the right', 'Neem die afrit regs', 'Phuma ngasekunene');
      case 'RoundaboutEnter':
        final n = s.exit;
        if (n == null || n < 1) return pick('Enter the roundabout', 'Ry die sirkel binne', 'Ngena kwisangqa');
        return pick('At the roundabout, take the ${_ordinal(n, 'en')} exit', 'By die sirkel, neem die ${_ordinal(n, 'af')} afrit',
            'Kwisangqa, thatha indlela ${_ordinal(n, 'xh')} yokuphuma');
      case 'RoundaboutExit':
        return pick('Leave the roundabout', 'Verlaat die sirkel', 'Phuma kwisangqa');
      case 'Destination':
      case 'DestinationLeft':
      case 'DestinationRight':
        return pick('You have arrived', 'Jy het aangekom', 'Ufikile');
      default:
        return null;
    }
  }
}

/// Speaks directions on the phone, tablet, computer or browser. Falls back to English when the device has no
/// voice for the chosen language. On iPhone browsers the first words must follow a tap (the speaker button).
class GeoVoice {
  GeoVoice._();

  static final _tts = FlutterTts();
  static bool _ready = false;
  static String? _current;
  static final _missing = <String>{};

  /// Off until switched on again (kept while the app is open).
  static bool muted = false;

  static const _locales = {'en': ['en-ZA', 'en-GB', 'en-US'], 'af': ['af-ZA', 'af'], 'xh': ['xh-ZA', 'xh']};

  /// Says [text] in [lang]. [english] is said instead when the device has no voice for [lang].
  static Future<void> say(String text, {String lang = 'en', String? english}) async {
    if (muted || text.isEmpty) return;
    try {
      if (!_ready) {
        await _tts.awaitSpeakCompletion(false);
        await _tts.setSpeechRate(0.5);
        _ready = true;
      }
      var useLang = lang;
      var words = text;
      if (!await _use(lang)) {
        useLang = 'en';
        words = english ?? text;
        await _use('en');
      }
      _current = useLang;
      await _tts.speak(words);
    } catch (_) {
      // No speech on this device: the directions still show on screen.
    }
  }

  /// True when the device can speak [lang]; also switches to it.
  static Future<bool> _use(String lang) async {
    if (_current == lang) return true;
    if (_missing.contains(lang)) return false;
    for (final loc in _locales[lang] ?? const ['en-ZA']) {
      try {
        final ok = await _tts.isLanguageAvailable(loc);
        if (ok == true || ok == 1) {
          await _tts.setLanguage(loc);
          _current = lang;
          return true;
        }
      } catch (_) {}
    }
    _missing.add(lang);
    return false;
  }

  static Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
