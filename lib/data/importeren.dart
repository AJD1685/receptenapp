/// Recepten herkennen uit een webpagina, geplakte tekst, een bijschrift van
/// social media of uitgeschreven spraak uit een video. Zonder AI: met vaste
/// regels, dus de gebruiker controleert het resultaat altijd nog.
library;

import 'dart:convert';
import 'dart:math' show Point, atan2, cos, max, min, sin;

import 'hoeveelheid.dart';
import 'models.dart';

part 'foto_indeling.dart';

/// Een recept dat uit een import komt, nog niet opgeslagen.
class Concept {
  Concept({
    this.naam = '',
    this.personen,
    this.tijdSnijden = 0,
    this.tijdKoken = 0,
    this.tijdBakken = 0,
    List<Ingredient>? ingredienten,
    List<String>? stappen,
    this.bron = '',
    this.fotoUrl,
  }) : ingredienten = ingredienten ?? [],
       stappen = stappen ?? [];

  String naam;
  int? personen;
  int tijdSnijden;
  int tijdKoken;
  int tijdBakken;
  final List<Ingredient> ingredienten;
  final List<String> stappen;
  String bron;
  String? fotoUrl;

  bool get leeg => ingredienten.isEmpty && stappen.isEmpty;

  /// Vult lege onderdelen aan met die van [ander].
  void aanvullen(Concept ander) {
    if (naam.isEmpty) naam = ander.naam;
    personen ??= ander.personen;
    if (tijdSnijden == 0) tijdSnijden = ander.tijdSnijden;
    if (tijdKoken == 0) tijdKoken = ander.tijdKoken;
    if (tijdBakken == 0) tijdBakken = ander.tijdBakken;
    if (ingredienten.isEmpty) ingredienten.addAll(ander.ingredienten);
    if (stappen.isEmpty) stappen.addAll(ander.stappen);
    fotoUrl ??= ander.fotoUrl;
  }
}

// ---------------------------------------------------------------------------
// Hulpjes voor tekst uit HTML
// ---------------------------------------------------------------------------

const _entiteiten = {
  'amp': '&',
  'lt': '<',
  'gt': '>',
  'quot': '"',
  'apos': "'",
  'nbsp': ' ',
  'euml': 'ë',
  'eacute': 'é',
  'egrave': 'è',
  'ecirc': 'ê',
  'iuml': 'ï',
  'ouml': 'ö',
  'uuml': 'ü',
  'auml': 'ä',
  'aacute': 'á',
  'agrave': 'à',
  'oacute': 'ó',
  'ccedil': 'ç',
  'ntilde': 'ñ',
  'deg': '°',
  'frac12': '½',
  'frac14': '¼',
  'frac34': '¾',
  'ndash': '–',
  'mdash': '—',
  'hellip': '…',
  'rsquo': '’',
  'lsquo': '‘',
  'rdquo': '”',
  'ldquo': '“',
  'times': '×',
};

/// "&amp;" → "&", "&#233;" → "é", enzovoort.
String ontsleutel(String s) => s.replaceAllMapped(RegExp(r'&(#[xX][0-9a-fA-F]+|#\d+|[a-zA-Z]+\d*);'), (m) {
  final c = m.group(1)!;
  if (c.startsWith('#')) {
    final code = c[1] == 'x' || c[1] == 'X' ? int.tryParse(c.substring(2), radix: 16) : int.tryParse(c.substring(1));
    return code == null || code > 0x10FFFF ? m.group(0)! : String.fromCharCode(code);
  }
  return _entiteiten[c] ?? m.group(0)!;
});

/// Tekst uit een stukje HTML: tags weg, entiteiten omgezet, spaties netjes.
String _platteTekst(String html) =>
    ontsleutel(html.replaceAll(RegExp(r'<[^>]+>'), ' ')).replaceAll(RegExp(r'\s+'), ' ').trim();

/// HTML naar regels tekst: alinea's, lijstjes en kopjes op een eigen regel.
String htmlNaarRegels(String html) {
  var t = html
      .replaceAll(
        RegExp(r'<(script|style|noscript|svg|nav|footer|header)\b.*?</\1>', caseSensitive: false, dotAll: true),
        ' ',
      )
      .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), ' ')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</?(p|div|li|h[1-6]|tr|ul|ol|section|article)\b[^>]*>', caseSensitive: false), '\n');
  t = ontsleutel(t.replaceAll(RegExp(r'<[^>]+>'), ' '));
  return [
    for (final r in t.split('\n'))
      if (r.trim().isNotEmpty) r.replaceAll(RegExp(r'[ \t ]+'), ' ').trim(),
  ].join('\n');
}

/// Leest "PT1H30M", "P0DT0H45M" of "PT90M" als aantal minuten.
int minutenUitDuur(Object? waarde) {
  if (waarde is num) return waarde.toInt();
  if (waarde is! String) return 0;
  final m = RegExp(
    r'^P(?:(\d+)D)?(?:T(?:(\d+(?:\.\d+)?)H)?(?:(\d+(?:\.\d+)?)M)?(?:\d+(?:\.\d+)?S)?)?$',
    caseSensitive: false,
  ).firstMatch(waarde.trim());
  if (m == null) return _minutenUitTekst(waarde);
  final d = int.tryParse(m.group(1) ?? '') ?? 0;
  final h = double.tryParse(m.group(2) ?? '') ?? 0;
  final min = double.tryParse(m.group(3) ?? '') ?? 0;
  return (d * 24 * 60 + h * 60 + min).round();
}

/// "1 uur en 15 minuten", "45 min", "1,5 uur" → minuten.
int _minutenUitTekst(String t) {
  var totaal = 0.0;
  for (final m in RegExp(
    r'(\d+(?:[.,]\d+)?)\s*(uur|u\b|h\b|hours?|hrs?|min|minuten|minutes?|m\b)',
    caseSensitive: false,
  ).allMatches(t)) {
    final v = double.tryParse(m.group(1)!.replaceAll(',', '.')) ?? 0;
    totaal += m.group(2)!.toLowerCase().startsWith(RegExp('[uh]')) ? v * 60 : v;
  }
  return totaal.round();
}

int? _eersteGetal(Object? waarde) {
  if (waarde is num) return waarde > 0 ? waarde.round() : null;
  if (waarde is List) {
    for (final w in waarde) {
      final g = _eersteGetal(w);
      if (g != null) return g;
    }
    return null;
  }
  if (waarde is String) {
    final m = RegExp(r'\d+').firstMatch(waarde);
    final g = m == null ? null : int.tryParse(m.group(0)!);
    return g != null && g > 0 && g < 100 ? g : null;
  }
  return null;
}

// ---------------------------------------------------------------------------
// Webpagina's
// ---------------------------------------------------------------------------

final _ldJson = RegExp(
  r'''<script[^>]*type\s*=\s*["']?application/ld\+json["']?[^>]*>(.*?)</script>''',
  caseSensitive: false,
  dotAll: true,
);

/// Leest een receptpagina. De meeste receptensites zetten het recept in een
/// vast formaat (schema.org/Recipe); anders kijken we naar de tekst op de pagina.
/// Geeft null als er geen recept te vinden is.
Concept? uitHtml(String html, {String bron = ''}) {
  final meta = metaGegevens(html);
  for (final m in _ldJson.allMatches(html)) {
    final recept = _zoekRecept(_leesJson(m.group(1)!));
    if (recept != null) {
      final c = _uitSchema(recept)..bron = bron;
      c.fotoUrl ??= meta['og:image'];
      if (!c.leeg) return c;
    }
  }
  // Geen vast formaat: de tekst van de pagina, vanaf het kopje "Ingrediënten".
  final regels = htmlNaarRegels(html);
  final c = uitTekst(regels, alleenMetKopjes: true)
    ..bron = bron
    ..fotoUrl = meta['og:image'] ?? meta['twitter:image'];
  final titel = meta['og:title'] ?? meta['title'];
  if (titel != null && titel.isNotEmpty) c.naam = titel;
  return c.leeg ? null : c;
}

Object? _leesJson(String tekst) {
  final t = tekst.trim();
  try {
    return jsonDecode(t);
  } catch (_) {
    // Sommige sites zetten echte regeleinden in tekst; die mogen niet in JSON.
    try {
      return jsonDecode(t.replaceAll(RegExp(r'[\r\n\t]+'), ' '));
    } catch (_) {
      return null;
    }
  }
}

bool _isRecept(Map<Object?, Object?> m) {
  final type = m['@type'];
  return type == 'Recipe' || (type is List && type.contains('Recipe'));
}

Map<Object?, Object?>? _zoekRecept(Object? json, [int diepte = 0]) {
  if (diepte > 6 || json == null) return null;
  if (json is Map) {
    if (_isRecept(json)) return json;
    for (final v in json.values) {
      final r = _zoekRecept(v, diepte + 1);
      if (r != null) return r;
    }
  } else if (json is List) {
    for (final v in json) {
      final r = _zoekRecept(v, diepte + 1);
      if (r != null) return r;
    }
  }
  return null;
}

Concept _uitSchema(Map<Object?, Object?> r) {
  String tekst(Object? v) => v is String ? _platteTekst(v) : '';
  final voorbereiding = minutenUitDuur(r['prepTime']);
  var koken = minutenUitDuur(r['cookTime']);
  final totaal = minutenUitDuur(r['totalTime']);
  if (koken == 0 && totaal > voorbereiding) koken = totaal - voorbereiding;
  final ingredienten = r['recipeIngredient'] ?? r['ingredients'];
  return Concept(
    naam: tekst(r['name']),
    personen: _eersteGetal(r['recipeYield']),
    tijdSnijden: voorbereiding,
    tijdKoken: koken,
    ingredienten: [
      if (ingredienten is List)
        for (final i in ingredienten)
          if (tekst(i).isNotEmpty) leesIngredientRegel(tekst(i)),
    ],
    stappen: _stappenUitSchema(r['recipeInstructions']),
    fotoUrl: _afbeelding(r['image']),
  );
}

List<String> _stappenUitSchema(Object? v) {
  if (v is String) {
    // Soms één lap HTML of tekst met regeleinden.
    return leesStappen(htmlNaarRegels(v));
  }
  if (v is List) {
    return [for (final s in v) ..._stappenUitSchema(s)];
  }
  if (v is Map) {
    if (v['itemListElement'] != null) return _stappenUitSchema(v['itemListElement']);
    final t = v['text'] ?? v['name'];
    if (t is String) return _stappenUitSchema(t);
  }
  return const [];
}

String? _afbeelding(Object? v) {
  if (v is String && v.startsWith('http')) return v;
  if (v is List) {
    for (final a in v) {
      final u = _afbeelding(a);
      if (u != null) return u;
    }
  }
  if (v is Map) return _afbeelding(v['url'] ?? v['contentUrl']);
  return null;
}

/// De meta-gegevens van een pagina: og:title, og:description, og:image, title.
Map<String, String> metaGegevens(String html) {
  final uit = <String, String>{};
  final attr = RegExp(r'''([a-zA-Z:_-]+)\s*=\s*("([^"]*)"|'([^']*)')''');
  for (final m in RegExp(r'<meta\s[^>]*>', caseSensitive: false).allMatches(html)) {
    final a = <String, String>{
      for (final x in attr.allMatches(m.group(0)!)) x.group(1)!.toLowerCase(): x.group(3) ?? x.group(4) ?? '',
    };
    final sleutel = (a['property'] ?? a['name'] ?? a['itemprop'])?.toLowerCase();
    final inhoud = a['content'];
    if (sleutel != null && inhoud != null && inhoud.isNotEmpty) {
      uit.putIfAbsent(sleutel, () => ontsleutel(inhoud).trim());
    }
  }
  final titel = RegExp(r'<title[^>]*>(.*?)</title>', caseSensitive: false, dotAll: true).firstMatch(html);
  if (titel != null) uit['title'] = _platteTekst(titel.group(1)!);
  return uit;
}

// ---------------------------------------------------------------------------
// Geplakte tekst en bijschriften
// ---------------------------------------------------------------------------

final _kopIngredienten = RegExp(
  r'^(ingredi[eë]nten|benodigdheden|boodschappen(lijst)?|wat heb je nodig|je hebt nodig|nodig|ingredients|what you need)\b',
  caseSensitive: false,
);
final _kopBereiding = RegExp(
  r'^(bereiding(swijze)?|werkwijze|instructies|zo maak je (het|dit|deze)|zo doe je het|aan de slag|methode|stappen|stappenplan|recept|instructions|method|directions|preparation)\b',
  caseSensitive: false,
);
final _personen = RegExp(
  r'(\d+)\s*(personen|persoon|pers\b\.?|porties|portie|servings|people)|voor\s+(\d+)\s*(p\b|pers|personen|mensen)',
  caseSensitive: false,
);
final _tijd = RegExp(
  r'^(voorbereidings|bereidings|kook|oven|bak|wacht|totale |totaal|prep |cook )?tijd\b|^(voorbereiding|oventijd|kooktijd|baktijd)\b|^(prep|cook|total) time\b',
  caseSensitive: false,
);
final _genummerd = RegExp(r'^(stap\s*)?\d+\s*[.):]\s+', caseSensitive: false);
final _opsomming = RegExp(r'^[-•*·–▪︎✔✓☐◦>]+\s*');
final _begintMetGetal = RegExp(r'^(\d|[½¼¾⅓⅔⅛])');

/// Emoji en andere plaatjes-tekens weghalen (veel bijschriften gebruiken die als opsomming).
String _zonderEmoji(String s) => s
    .replaceAll(
      RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{FE0F}\u{200D}\u{20E3}]', unicode: true),
      ' ',
    )
    .replaceAll(RegExp(r'[ \t]+'), ' ');

bool _lijktIngredient(String regel) {
  final t = regel.replaceFirst(_opsomming, '');
  final woorden = t.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
  if (t.isEmpty || t.length > 80) return false;
  if (_genummerd.hasMatch(t) && woorden > 6) return false;
  if (_begintMetGetal.hasMatch(t)) {
    // "1 el gefrituurde rozemarijn en rode peper": met een eenheid mag het wat langer.
    final tweede = t.split(RegExp(r'\s+')).skip(1).firstOrNull?.toLowerCase().replaceAll('.', '');
    return woorden <= (bekendeEenheden.contains(tweede) ? 12 : 9);
  }
  return _opsomming.hasMatch(regel) && woorden <= 6;
}

bool _isKop(String regel) => regel.length <= 60;

/// Haalt personen en tijden uit een regel; geeft true als de regel daarmee "op" is.
bool _leesKenmerken(String regel, Concept c) {
  final p = _personen.firstMatch(regel);
  if (p != null && c.personen == null) {
    c.personen = int.tryParse(p.group(1) ?? p.group(3) ?? '');
  }
  final t = regel.toLowerCase();
  if (_tijd.hasMatch(t)) {
    final min = _minutenUitTekst(t);
    if (min > 0) {
      if (t.startsWith(RegExp('voorbereiding|prep'))) {
        c.tijdSnijden = min;
      } else if (t.startsWith(RegExp('oven|bak'))) {
        c.tijdBakken = min;
      } else if (c.tijdKoken == 0) {
        c.tijdKoken = min;
      }
    }
    return true;
  }
  if (p != null && regel.length < 90 && RegExp(r'\bmin', caseSensitive: false).hasMatch(regel)) {
    final m = RegExp(r'(\d+)\s*(min|uur)', caseSensitive: false).firstMatch(regel);
    if (m != null && c.tijdKoken == 0) c.tijdKoken = _minutenUitTekst(m.group(0)!);
    return true;
  }
  return p != null && regel.length < 30;
}

/// Leest een recept uit gewone tekst: een mail, notitie of bijschrift.
/// Herkent kopjes zoals "Ingrediënten" en "Bereiding"; zonder kopjes gokt hij per
/// regel of het een ingrediënt (kort, begint met een hoeveelheid) of een stap is.
/// Met [alleenMetKopjes] (voor webpagina's vol menu's) alleen als er kopjes zijn.
Concept uitTekst(String tekst, {bool alleenMetKopjes = false}) {
  final c = Concept();
  var t = tekst.replaceAll('\r', '');
  // Bijschriften van TikTok en Instagram komen soms zonder regeleinden binnen,
  // met alleen dubbele spaties of genummerde stappen als scheiding.
  if ('\n'.allMatches(t).length < 3 && t.length > 150) {
    t = t
        .replaceAll(RegExp(r'[ \t]{2,}'), '\n')
        .replaceAllMapped(RegExp(r'\s(\d{1,2}[.)]\s+[A-Z])'), (m) => '\n${m.group(1)}');
  }
  final regels = [
    for (final r in _zonderEmoji(t).split('\n'))
      if (r.trim().isNotEmpty && !RegExp(r'^(#\S+\s*)+$').hasMatch(r.trim()))
        r.replaceAll(RegExp(r'(\s#\S+)+\s*$'), '').trim(),
  ].where((r) => r.isNotEmpty).toList();

  final heeftKopjes = regels.any((r) => _isKop(r) && (_kopIngredienten.hasMatch(r) || _kopBereiding.hasMatch(r)));
  if (alleenMetKopjes && !regels.any((r) => _isKop(r) && _kopIngredienten.hasMatch(r))) return c;

  // Staat er ook een kopje "Ingrediënten", dan zijn de benodigdheden het keukengerei.
  bool isGerei(String r) => _isKop(r) && r.toLowerCase().startsWith('benodigdheden');
  final gereiOverslaan = regels.any((r) => _isKop(r) && _kopIngredienten.hasMatch(r) && !isGerei(r));

  String? stand; // null (begin), 'ing', 'stap' of 'gerei'
  final voorKopjes = <String>[];
  for (final regel in regels) {
    if (gereiOverslaan && isGerei(regel)) {
      stand = 'gerei';
      continue;
    }
    if (_isKop(regel) && _kopIngredienten.hasMatch(regel)) {
      stand = 'ing';
      _leesKenmerken(regel, c);
      continue;
    }
    if (_isKop(regel) && _kopBereiding.hasMatch(regel)) {
      stand = 'stap';
      continue;
    }
    if (_leesKenmerken(regel, c)) continue;
    if (heeftKopjes) {
      switch (stand) {
        case 'ing':
          // Tussenkopjes zoals "Voor de saus:" overslaan.
          if (regel.endsWith(':') && !_begintMetGetal.hasMatch(regel)) continue;
          c.ingredienten.add(leesIngredientRegel(regel));
        case 'stap':
          _voegStapToe(c.stappen, regel);
        case 'gerei':
          break;
        default:
          voorKopjes.add(regel);
      }
    } else {
      if (c.naam.isEmpty &&
          c.ingredienten.isEmpty &&
          c.stappen.isEmpty &&
          !_lijktIngredient(regel) &&
          regel.length <= 80) {
        c.naam = regel;
      } else if (_lijktIngredient(regel) && c.stappen.isEmpty) {
        c.ingredienten.add(leesIngredientRegel(regel));
      } else if (_lijktIngredient(regel) && regel.length < 40 && !_genummerd.hasMatch(regel)) {
        c.ingredienten.add(leesIngredientRegel(regel));
      } else {
        _voegStapToe(c.stappen, regel);
      }
    }
  }
  if (heeftKopjes && voorKopjes.isNotEmpty) {
    final eerste = voorKopjes.first;
    if (eerste.length <= 80) c.naam = eerste;
  }
  c.naam = c.naam.replaceFirst(_opsomming, '').replaceAll(RegExp(r'[:!.]+$'), '').trim();
  return c;
}

void _voegStapToe(List<String> stappen, String regel) {
  final t = regel.replaceFirst(_opsomming, '').replaceFirst(_genummerd, '').trim();
  if (t.isEmpty) return;
  final genummerd = _genummerd.hasMatch(regel.replaceFirst(_opsomming, ''));
  // Een losse korte regel zonder nummer hoort meestal bij de vorige stap.
  if (!genummerd && stappen.isNotEmpty && t.length < 40 && !stappen.last.endsWith('.')) {
    stappen[stappen.length - 1] = '${stappen.last} $t';
  } else {
    stappen.add(t);
  }
}

// ---------------------------------------------------------------------------
// Social media
// ---------------------------------------------------------------------------

enum Platform { tiktok, instagram, facebook, youtube, pinterest }

/// Van welk platform een link is, of null voor een gewone website.
Platform? platformVan(Uri u) {
  final h = u.host.toLowerCase().replaceFirst(RegExp(r'^(www|m|vm|vt)\.'), '');
  if (h == 'tiktok.com' || h.endsWith('.tiktok.com')) return Platform.tiktok;
  if (h == 'instagram.com' || h == 'instagr.am') return Platform.instagram;
  if (h == 'facebook.com' || h == 'fb.watch' || h == 'fb.com') return Platform.facebook;
  if (h == 'youtube.com' || h == 'youtu.be' || h == 'music.youtube.com') return Platform.youtube;
  if (h.startsWith('pinterest.') || h == 'pin.it') return Platform.pinterest;
  return null;
}

/// De eerste link in een stuk tekst (bijvoorbeeld uit het deelmenu van een app).
Uri? eersteLink(String tekst) {
  final m = RegExp(r'''https?://[^\s<>"']+''').firstMatch(tekst);
  if (m == null) return null;
  final url = m.group(0)!.replaceAll(RegExp(r'[).,!?]+$'), '');
  return Uri.tryParse(url);
}

/// Haalt het eigenlijke bijschrift uit een Instagram/Facebook-omschrijving zoals
/// '1.234 likes, 56 comments - naam on 1 December 2026: "Pasta pesto ..."'.
String bijschrift(String omschrijving) {
  final m = RegExp(
    r'^[^"“]*?(likes?|vind-ik-leuks?|reacties|comments|on Instagram|op Instagram)[^"“]*?[:\-]\s*["“](.*)["”]\s*\.?\s*$',
    caseSensitive: false,
    dotAll: true,
  ).firstMatch(omschrijving.trim());
  return (m?.group(2) ?? omschrijving).trim();
}

const _telwoorden = {
  'een': 1.0,
  'één': 1.0,
  'twee': 2.0,
  'drie': 3.0,
  'vier': 4.0,
  'vijf': 5.0,
  'zes': 6.0,
  'zeven': 7.0,
  'acht': 8.0,
  'tien': 10.0,
  'halve': 0.5,
  'half': 0.5,
  'anderhalve': 1.5,
  'anderhalf': 1.5,
};

const _stopwoorden = {
  'en',
  'in',
  'op',
  'met',
  'toe',
  'erbij',
  'erin',
  'bij',
  'voor',
  'of',
  'dan',
  'die',
  'dat',
  'je',
  'jij',
  'we',
  'ik',
  'de',
  'het',
  'een',
  'er',
  'is',
  'zo',
  'ook',
  'nog',
  'wat',
  'van',
  'aan',
  'pleur',
  'gooi',
  'doe',
  'doen',
  'mee',
};

/// Leest een recept uit uitgeschreven spraak (ondertitels of spraakherkenning).
/// Daar zitten geen regels of kopjes in: hoeveelheden met een eenheid ("200 gram
/// kipfilet", "twee eetlepels olie") worden ingrediënten, de rest wordt in stappen
/// van een paar zinnen verdeeld. Dit vraagt altijd nog wat nawerk.
Concept uitSpraak(String tekst) {
  final c = Concept();
  final schoon = tekst
      .replaceAll(RegExp(r'\[[^\]]*\]|\([^)]*muziek[^)]*\)', caseSensitive: false), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (schoon.isEmpty) return c;
  final eenheden = bekendeEenheden.map(RegExp.escape).join('|');
  final getal = r'\d+(?:[.,]\d+)?|' + _telwoorden.keys.join('|');
  final hoeveelheid = RegExp(
    '\\b($getal)\\s+($eenheden)\\b\\s+(?:van\\s+de\\s+|van\\s+|aan\\s+)?([a-zA-ZÀ-ÿ-]+(?:\\s+[a-zA-ZÀ-ÿ-]+)?)',
    caseSensitive: false,
  );
  final gezien = <String>{};
  for (final m in hoeveelheid.allMatches(schoon)) {
    final g = m.group(1)!.toLowerCase();
    final waarde = _telwoorden[g] ?? double.tryParse(g.replaceAll(',', '.'));
    final woorden = m.group(3)!.toLowerCase().split(RegExp(r'\s+')).where((w) => !_stopwoorden.contains(w)).toList();
    if (woorden.isEmpty || woorden.first.length < 3) continue;
    final naam = woorden.join(' ');
    if (gezien.add(naam)) {
      c.ingredienten.add(Ingredient(hoeveelheid: waarde, eenheid: korteEenheid(m.group(2)!.toLowerCase()), naam: naam));
    }
  }
  final zinnen = [
    for (final z in schoon.split(RegExp(r'(?<=[.!?])\s+')))
      if (z.trim().isNotEmpty) z.trim(),
  ];
  // Zonder leestekens (komt voor bij ondertitels): op lengte knippen.
  final stukken = zinnen.length == 1 && schoon.length > 300 ? _knip(schoon, 200) : zinnen;
  final buf = StringBuffer();
  for (final z in stukken) {
    buf.write(buf.isEmpty ? z : ' $z');
    if (buf.length > 160) {
      c.stappen.add(_hoofdletter(buf.toString()));
      buf.clear();
    }
  }
  if (buf.isNotEmpty) c.stappen.add(_hoofdletter(buf.toString()));
  return c;
}

/// "Sjiek voor weinig piek 1 | Pompoen-carpaccio POMPOEN-CARPACCIO" → "Pompoen-carpaccio".
String _netteNaam(String naam) {
  var n = naam.trim();
  if (n.contains('|')) n = n.split('|').map((d) => d.trim()).where((d) => d.isNotEmpty).lastOrNull ?? n;
  // Hetzelfde woord nog eens in hoofdletters (komt veel voor in bijschriften): weg.
  final woorden = n.split(RegExp(r'\s+'));
  final uit = <String>[];
  for (final w in woorden) {
    if (w.length > 2 && w == w.toUpperCase() && uit.any((u) => u.toLowerCase() == w.toLowerCase())) continue;
    uit.add(w);
  }
  n = uit.join(' ');
  if (n.length > 3 && n == n.toUpperCase()) n = _hoofdletter(n.toLowerCase());
  return n;
}

List<String> _knip(String t, int lengte) {
  final uit = <String>[];
  final woorden = t.split(' ');
  final buf = StringBuffer();
  for (final w in woorden) {
    buf.write(buf.isEmpty ? w : ' $w');
    if (buf.length >= lengte) {
      uit.add('${buf.toString()}.');
      buf.clear();
    }
  }
  if (buf.isNotEmpty) uit.add(buf.toString());
  return uit;
}

String _hoofdletter(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Een recept uit een post op social media: eerst het bijschrift (daar staat het
/// recept vaak gewoon in), aangevuld met wat er in de video gezegd wordt.
Concept uitSocial({
  String titel = '',
  String beschrijving = '',
  String spraak = '',
  String? fotoUrl,
  String bron = '',
}) {
  final c = uitTekst(bijschrift(beschrijving));
  if (c.ingredienten.isEmpty || c.stappen.isEmpty) {
    final s = uitSpraak(spraak);
    if (c.ingredienten.isEmpty) c.ingredienten.addAll(s.ingredienten);
    if (c.stappen.isEmpty) c.stappen.addAll(s.stappen);
  }
  c.naam = _netteNaam(c.naam);
  final t = _netteNaam(
    _zonderEmoji(bijschrift(titel)).replaceAll(RegExp(r'(\s*#\S+)+'), '').replaceAll(RegExp(r'(\.\.\.|…)$'), ''),
  );
  if (c.naam.isEmpty || c.naam.length > 60) c.naam = t.length <= 80 ? t : '${t.substring(0, 77).trim()}…';
  c
    ..bron = bron
    ..fotoUrl = fotoUrl;
  return c;
}
