/// Engelse recepten omzetten naar het Nederlands. Maten en bekende ingrediënten gaan
/// met vaste lijsten (betrouwbaarder dan losse woorden laten vertalen); de rest gaat
/// door een vertaler op het toestel, zie vertaler.dart.
library;

import 'importeren.dart';
import 'models.dart';

part 'engels_woorden.dart';
part 'engels_zinnen.dart';

double _opVijf(double v) => v < 20 ? v.roundToDouble() : (v / 5).round() * 5.0;

/// Leest een Engelse maat aan het begin van [rest] ("tbsp Honey", "oz beef").
/// Geeft null als er geen Engelse maat staat.
Ingredient? leesEngelseMaat(double hoeveelheid, String rest) {
  Ingredient? maak(double h, String eenheid, String naam) {
    final n = naam.trim().replaceFirst(RegExp(r'^of\s+', caseSensitive: false), '');
    return n.isEmpty ? null : Ingredient(hoeveelheid: h, eenheid: eenheid, naam: n);
  }

  String vorm(String maat) {
    final m = _maten[maat.toLowerCase()]!;
    return hoeveelheid > 1 ? m.$2 : m.$1;
  }

  // "1 (14 oz) can tomatoes" of "2 400g tins chopped tomatoes": de inhoud achter de naam.
  final blik = RegExp(
    r'^\(?(\d+(?:\.\d+)?)[\s-]*(oz|ounces?|g|grams?|ml)\.?\)?\s+(cans?|tins?|jars?|packets?|packages?)\s+(.+)$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (blik != null) {
    final inhoud = double.parse(blik.group(1)!);
    final soort = blik.group(2)!.toLowerCase();
    final reken = _omrekenen[soort];
    final tekst = reken != null
        ? '${_opVijf(inhoud * reken.$1).round()} g'
        : '${inhoud.round()} ${soort == 'ml' ? 'ml' : 'g'}';
    return maak(hoeveelheid, vorm(blik.group(3)!), '${blik.group(4)!.trim()} ($tekst)');
  }

  // Een stick boter is een Amerikaans pakje van 113 gram.
  final stick = RegExp(r'^sticks?\s+(?:of\s+)?((?:\w+\s+)?butter\b.*)$', caseSensitive: false).firstMatch(rest);
  if (stick != null) return maak(_opVijf(hoeveelheid * 113), 'g', stick.group(1)!);

  final vloeibaar = RegExp(r'^fl(?:uid)?\.?\s*(?:oz|ounces?)\.?\s+(.+)$', caseSensitive: false).firstMatch(rest);
  if (vloeibaar != null) return maak(_opVijf(hoeveelheid * 30), 'ml', vloeibaar.group(1)!);

  final m = RegExp(r'^([a-zA-Z]+)\.?(?=[\s/(])\s*(.+)$').firstMatch(rest);
  if (m == null) return null;
  final woord = m.group(1)!.toLowerCase();
  final naam = m.group(2)!;
  final reken = _omrekenen[woord];
  if (reken != null || woord == 'cup' || woord == 'cups') {
    // "1 lb / 450g beef" of "1 cup (240 ml) milk": de metrische maat staat er al bij.
    final metrisch = RegExp(
      r'^[/(]\s*(\d+(?:\.\d+)?)\s*(g|kg|ml|l|grams?)\b\.?\s*\)?\s*(.+)$',
      caseSensitive: false,
    ).firstMatch(naam);
    if (metrisch != null) {
      final eenheid = metrisch.group(2)!.toLowerCase();
      return maak(double.parse(metrisch.group(1)!), eenheid.startsWith('gram') ? 'g' : eenheid, metrisch.group(3)!);
    }
  }
  if (reken != null) return maak(_opVijf(hoeveelheid * reken.$1), reken.$2, naam);
  return _maten.containsKey(woord) ? maak(hoeveelheid, vorm(woord), naam) : null;
}

// ---------------------------------------------------------------------------
// Is het Engels?
// ---------------------------------------------------------------------------

final _engels = RegExp(
  r'\b(the|and|with|until|into|add|for|from|to|about|chopped|minced|sliced|ground|fresh|cook|stir|heat|serve|bake|minutes|hours?)\b',
  caseSensitive: false,
);
final _nederlands = RegExp(
  r'\b(de|het|een|en|met|tot|voor|van|voeg|toe|naar|gehakte?|gesneden|gemalen|verse|kook|roer|verhit|serveer|bak|minuten|uur)\b',
  caseSensitive: false,
);

/// Of het recept (grotendeels) Engels is.
bool isEngels(Concept c) {
  final tekst = [c.naam, for (final i in c.ingredienten) i.naam, ...c.stappen].join(' \n ');
  var engels = _engels.allMatches(tekst).length;
  for (final i in c.ingredienten) {
    final kern = i.naam.split(RegExp(r'\s*[(,]')).first.trim().toLowerCase();
    // Woorden die in beide talen hetzelfde zijn (zoals "water") zeggen niets.
    if ((_ingredienten[kern] ?? kern) != kern) engels++;
  }
  return engels >= 3 && engels > _nederlands.allMatches(tekst).length * 2;
}

// ---------------------------------------------------------------------------
// Ingrediënten en zinnen
// ---------------------------------------------------------------------------

String _enkeleSpaties(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// De naam volgens de woordenlijst, of null als die er niet in staat.
String? _uitLijst(String kern) {
  var k = _enkeleSpaties(kern.toLowerCase().replaceAll('’', "'"));
  // "boneless skinless chicken thighs" → "kippendijen zonder bot en vel".
  final bot = RegExp(r'\bboneless\b').hasMatch(k), vel = RegExp(r'\bskinless\b').hasMatch(k);
  k = _enkeleSpaties(k.replaceAll(RegExp(r'\b(boneless|skinless)\b(\s+and\b)?'), ''));
  final achter = bot && vel ? ' zonder bot en vel' : (bot ? ' zonder bot' : (vel ? ' zonder vel' : ''));

  var naarSmaak = '';
  if (k.endsWith(' to taste')) {
    naarSmaak = ' naar smaak';
    k = k.substring(0, k.length - ' to taste'.length).trim();
  }
  final voor = <String>[];
  while (true) {
    final naam = _ingredienten[k];
    if (naam != null) {
      final woorden = _hetWoorden.contains(naam) ? voor.map((w) => _zonderE[w] ?? w) : voor;
      return [...woorden, naam].join(' ') + achter + naarSmaak;
    }
    final spatie = k.indexOf(' ');
    if (spatie < 0) return null;
    final bewerking = _bewerkingen[k.substring(0, spatie)];
    if (bewerking == null) return null;
    voor.add(bewerking);
    k = k.substring(spatie + 1);
  }
}

/// "(See notes.)" verwijst naar tekst die niet meekomt: weg ermee.
String _zonderVerwijzing(String s) => _enkeleSpaties(
  s
      .replaceAll(
        RegExp(r'[,;.]?\s*\b(see|read)\s+(the\s+)?(recipe\s+)?notes?\b(\s+(below|above))?\.?', caseSensitive: false),
        '',
      )
      .replaceAll(RegExp(r'\(\s*[.,;]?\s*\)'), '')
      .replaceAllMapped(RegExp(r'\s+([),])'), (m) => m[1]!),
);

/// Engelse zin klaarzetten voor de vertaler: afkortingen uitschrijven en Fahrenheit omrekenen.
String voorbereid(String zin) {
  const graden = r'(?:°|º|degrees?|deg\.?)?\s*';
  const getal = r'(\d[\d/.,½¼¾\s-]*)';
  final t = zin
      .replaceAll(RegExp(r'[{}]'), '')
      // Staat de temperatuur er ook in Celsius bij, dan is Fahrenheit overbodig.
      .replaceAllMapped(
        RegExp('(\\d{2,3})\\s*${graden}C\\b\\s*(?:fan)?\\s*[/(|]\\s*\\d{3}\\s*${graden}F\\b\\)?', caseSensitive: false),
        (m) => '${m[1]} °C',
      )
      .replaceAllMapped(
        RegExp('\\d{3}\\s*${graden}F\\b\\s*[/(|]\\s*(\\d{2,3})\\s*${graden}C\\b\\)?', caseSensitive: false),
        (m) => '${m[1]} °C',
      )
      .replaceAllMapped(
        RegExp(r'\b(\d{3})\s*(?:°|º|degrees?|deg\.?)\s*(?:F\b|Fahrenheit)', caseSensitive: false),
        (m) => '${((int.parse(m[1]!) - 32) * 5 / 90).round() * 10} °C',
      )
      .replaceAllMapped(
        RegExp('$getal(?:tbsps?|tbps|tbs|tblsp)\\b\\.?', caseSensitive: false),
        (m) => '${m[1]!.trim()} tablespoons',
      )
      .replaceAllMapped(RegExp('${getal}tsps?\\b\\.?', caseSensitive: false), (m) => '${m[1]!.trim()} teaspoons')
      // "HIGH", "NOT": hoofdletters brengen de vertaler in de war.
      .replaceAllMapped(RegExp(r'\b[A-Z]{3,}\b'), (m) => m[0]!.toLowerCase());
  return _vervang(t, _eenvoudiger);
}

/// Zet woorden recht die de vertaler te letterlijk nam.
String nabewerkt(String zin) => _vervang(zin, _rechtgezet);

String _hoofdletter(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
String _alsWoord(String s) {
  final t = s.replaceFirst(RegExp(r'\.$'), '');
  return t.length > 1 && t[1] == t[1].toLowerCase() ? t[0].toLowerCase() + t.substring(1) : t;
}

/// Een stukje tekst dat pas bekend is als de vertaler klaar is.
typedef _Later = String Function(List<String> antwoord);

/// Vertaalt een Engels recept in één keer; [vertaal] krijgt alle zinnen die niet in
/// de vaste lijsten staan en geeft ze in dezelfde volgorde terug.
Future<void> vertaalConcept(Concept c, Future<List<String>> Function(List<String> engels) vertaal) async {
  final vraag = <String>[];
  _Later vast(String s) =>
      (_) => s;
  _Later uitVertaler(String s) {
    final plek = vraag.length;
    vraag.add(voorbereid(s));
    return (a) => nabewerkt(a[plek].trim());
  }

  _Later alsWoord(String s) {
    final v = uitVertaler(s);
    return (a) => _alsWoord(v(a));
  }

  _Later opmerking(String s) {
    final schoon = s.trim().replaceFirst(RegExp(r'\.$'), '');
    final bekend = _opmerkingen[schoon.toLowerCase()];
    if (bekend != null) return vast(bekend);
    if (RegExp(r'^[\d.,\s]*(g|kg|ml|l|cm)?$').hasMatch(schoon)) return vast(schoon);
    return alsWoord(schoon);
  }

  _Later naam(String origineel) {
    // "Boneless, skinless chicken thighs": die komma hoort bij de naam.
    final s = _zonderVerwijzing(origineel)
        .replaceFirstMapped(RegExp(r'^(boneless|skinless),\s*', caseSensitive: false), (m) => '${m[1]} ');
    final m = RegExp(r'^([^(,]*)(.*)$', dotAll: true).firstMatch(s)!;
    final kern = m.group(1)!.trim();
    final bekend = kern.isEmpty ? '' : _uitLijst(kern);
    final delen = <_Later>[bekend != null ? vast(bekend) : alsWoord(kern)];
    for (final d in RegExp(r'\(([^)]*)\)?|,\s*([^(,]+)').allMatches(m.group(2)!)) {
      final haakjes = d.group(1);
      final tekst = (haakjes ?? d.group(2)!).trim();
      if (tekst.isEmpty) continue;
      final o = opmerking(tekst);
      delen.add(haakjes != null ? (a) => ' (${o(a)})' : (a) => ', ${o(a)}');
    }
    return (a) => [for (final d in delen) d(a)].join().trim();
  }

  // Per zin vertalen geeft een beter resultaat dan een hele alinea.
  _Later alinea(String s) {
    final zinnen = [
      for (final z in s.split(RegExp(r'(?<=[.!?])\s+(?=[A-Z])')))
        if (z.trim().isNotEmpty) uitVertaler(z.trim()),
    ];
    return (a) => [for (final z in zinnen) z(a)].join(' ');
  }

  final titel = c.naam.isEmpty ? vast('') : uitVertaler(_titelVoorbereid(c.naam));
  final namen = [for (final i in c.ingredienten) naam(i.naam)];
  final stappen = [for (final s in c.stappen) alinea(s)];
  final antwoord = vraag.isEmpty ? const <String>[] : await vertaal(vraag);
  if (antwoord.length != vraag.length) throw StateError('De vertaling is niet compleet.');

  c.naam = _hoofdletter(titel(antwoord)).replaceFirst(RegExp(r'\.$'), '');
  for (var n = 0; n < namen.length; n++) {
    final i = c.ingredienten[n];
    c.ingredienten[n] = Ingredient(hoeveelheid: i.hoeveelheid, eenheid: i.eenheid, naam: namen[n](antwoord));
  }
  for (var n = 0; n < stappen.length; n++) {
    c.stappen[n] = stappen[n](antwoord);
  }
}
