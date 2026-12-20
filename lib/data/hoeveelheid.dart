/// Hoeveelheden tonen, omrekenen en uit tekst halen.
library;

import 'engels.dart';
import 'models.dart';

/// Eenheden die we herkennen bij het intypen of plakken van ingrediënten.
const bekendeEenheden = <String>{
  'g',
  'gr',
  'gram',
  'kg',
  'kilo',
  'mg',
  'ml',
  'cl',
  'dl',
  'l',
  'liter',
  'el',
  'eetlepel',
  'eetlepels',
  'tl',
  'theelepel',
  'theelepels',
  'kop',
  'kopje',
  'kopjes',
  'koppen',
  'glas',
  'glazen',
  'blik',
  'blikje',
  'blikjes',
  'blikken',
  'pak',
  'pakje',
  'pakjes',
  'zak',
  'zakje',
  'zakjes',
  'bos',
  'bosje',
  'bosjes',
  'teen',
  'teentje',
  'teentjes',
  'snuf',
  'snufje',
  'scheut',
  'scheutje',
  'plak',
  'plakken',
  'plakjes',
  'stuk',
  'stuks',
  'blaadje',
  'blaadjes',
  'takje',
  'takjes',
  'handje',
  'handjes',
  'potje',
  'pot',
  'potten',
  'pakken',
  'klontje',
  'klontjes',
  'fles',
  'bol',
  'bollen',
  'bakje',
  'bakjes',
  'stengel',
  'stengels',
  'cm',
  'milliliter',
  'centiliter',
  'deciliter',
  'kilogram',
  'tenen',
  'eetlepeltje',
  'eetlepeltjes',
  'theelepeltje',
  'theelepeltjes',
  'mespunt',
  'mespuntje',
  'stukje',
  'stukjes',
  'plakje',
  'blokje',
  'blokjes',
  'druppel',
  'druppels',
  'scheutjes',
  'schijf',
  'schijfjes',
  'snufjes',
};

/// Eenheden die je weegt of afmeet; die ronden we af op hele getallen of vijftallen.
const _maateenheden = {'g', 'gr', 'gram', 'mg', 'ml', 'cl'};

const _breuken = {'½': 0.5, '¼': 0.25, '¾': 0.75, '⅓': 1 / 3, '⅔': 2 / 3, '⅛': 0.125};

/// Rekent een hoeveelheid om naar [factor] (nieuw aantal personen / oorspronkelijk).
double? omgerekend(double? hoeveelheid, double factor) => hoeveelheid == null ? null : hoeveelheid * factor;

/// Een getal leesbaar maken: "400", "1,5" wordt "1½", "0,25" wordt "¼".
String getalTekst(double waarde, String eenheid) {
  if (_maateenheden.contains(eenheid.toLowerCase())) {
    if (waarde >= 20) return '${(waarde / 5).round() * 5}';
    if (waarde >= 2) return '${waarde.round()}';
  }
  if (waarde >= 10) return '${waarde.round()}';
  final kwart = (waarde * 4).round() / 4;
  if ((kwart - waarde).abs() > 0.04 && waarde < 10) {
    // Geen mooie breuk: één decimaal.
    final r = (waarde * 10).round() / 10;
    return r == r.roundToDouble() ? '${r.toInt()}' : r.toString().replaceAll('.', ',');
  }
  final heel = kwart.floor();
  final rest = kwart - heel;
  final breuk = switch (rest) {
    0.25 => '¼',
    0.5 => '½',
    0.75 => '¾',
    _ => '',
  };
  if (heel == 0 && breuk.isEmpty) return '0';
  if (heel == 0) return breuk;
  return '$heel$breuk';
}

/// De tekst voor de hoeveelheidskolom, bijvoorbeeld "400 g" of "2 el".
String hoeveelheidTekst(Ingredient i, [double factor = 1]) {
  final h = omgerekend(i.hoeveelheid, factor);
  if (h == null) return '';
  final getal = getalTekst(h, i.eenheid);
  return i.eenheid.isEmpty ? getal : '$getal ${i.eenheid}';
}

/// Leest een getal zoals "2", "1,5", "1.5", "1/2", "½", "1½" of "1 1/2".
double? leesGetal(String tekst) {
  var t = tekst.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  var totaal = 0.0;
  for (final e in _breuken.entries) {
    if (t.endsWith(e.key)) {
      totaal += e.value;
      t = t.substring(0, t.length - e.key.length).trim();
      if (t.isEmpty) return totaal;
      break;
    }
  }
  final delen = t.split(RegExp(r'\s+'));
  for (final d in delen) {
    if (d.contains('/')) {
      final p = d.split('/');
      final a = double.tryParse(p[0]), b = p.length == 2 ? double.tryParse(p[1]) : null;
      if (a == null || b == null || b == 0) return null;
      totaal += a / b;
    } else {
      final v = double.tryParse(d);
      if (v == null) return null;
      totaal += v;
    }
  }
  return totaal;
}

final _getalBegin = RegExp(r'^(\d+\s+\d+/\d+|\d+/\d+|\d+(?:[.,]\d+)?\s*[½¼¾⅓⅔⅛]?|[½¼¾⅓⅔⅛])\s*');

/// Haalt hoeveelheid en eenheid uit een veld zoals "200 g" of "2".
({double? hoeveelheid, String eenheid}) leesHoeveelheid(String tekst) {
  final t = tekst.trim();
  final m = _getalBegin.firstMatch(t);
  final getalDeel = m?.group(1)?.trim() ?? '';
  final h = getalDeel.isEmpty ? null : leesGetal(getalDeel);
  final rest = h == null ? t : t.substring(m!.end).trim();
  return (hoeveelheid: h, eenheid: rest);
}

/// "eetlepels" → "el" en "theelepels" → "tl"; andere eenheden blijven zoals ze zijn.
String korteEenheid(String eenheid) => eenheid
    .replaceFirst(RegExp(r'^eetlepel(s|tjes?)?$', caseSensitive: false), 'el')
    .replaceFirst(RegExp(r'^theelepel(s|tjes?)?$', caseSensitive: false), 'tl');

/// Maakt van één regel tekst een ingrediënt: "2 el olijfolie", "400 g spaghetti",
/// "3 uien" of "zout naar smaak".
Ingredient leesIngredientRegel(String regel) {
  var t = regel.trim().replaceFirst(RegExp(r'^[-•*·–]\s*'), '').replaceAll('⁄', '/');
  // "a pinch of salt" is één snufje.
  t = t.replaceFirst(
    RegExp(r'^an?\s+(?=(pinch|dash|splash|drizzle|handful|bunch|knob|sprig|clove)\b)', caseSensitive: false),
    '1 ',
  );
  t = t.replaceFirst(RegExp(r'^(±|\+/-|ca\.?|circa)\s*(?=\d)', caseSensitive: false), '');
  // "2-3 el": neem het midden, dat rekent goed mee met het aantal personen.
  final bereik = RegExp(r'^(\d+)\s*(?:[-–—]|à|tot|to)\s*(\d+)(?=\s)').firstMatch(t);
  if (bereik != null) {
    final van = int.parse(bereik.group(1)!), tot = int.parse(bereik.group(2)!);
    if (tot > van) {
      final midden = (van + tot) / 2;
      t = '${midden == midden.roundToDouble() ? midden.round() : midden}${t.substring(bereik.end)}';
    }
  }
  final m = _getalBegin.firstMatch(t);
  final getalDeel = m?.group(1)?.trim() ?? '';
  final h = getalDeel.isEmpty ? null : leesGetal(getalDeel);
  if (h == null) return Ingredient(naam: t);
  t = t.substring(m!.end).trim();
  final engels = leesEngelseMaat(h, t);
  if (engels != null) return engels;
  final woorden = t.split(RegExp(r'\s+'));
  if (woorden.length > 1 && bekendeEenheden.contains(woorden.first.toLowerCase().replaceAll('.', ''))) {
    return Ingredient(
      hoeveelheid: h,
      eenheid: korteEenheid(woorden.first.replaceAll('.', '')),
      naam: woorden.skip(1).join(' '),
    );
  }
  return Ingredient(hoeveelheid: h, naam: t);
}

/// Splitst geplakte bereidingstekst in stappen: per regel of alinea,
/// zonder nummering zoals "1." of "Stap 2:".
List<String> leesStappen(String tekst) => [
  for (final r in tekst.split(RegExp(r'\n+')))
    if (r.trim().isNotEmpty) r.trim().replaceFirst(RegExp(r'^(stap\s*)?\d+\s*[.):-]?\s*', caseSensitive: false), ''),
].where((s) => s.isNotEmpty).toList();
