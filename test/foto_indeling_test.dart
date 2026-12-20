import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:receptenapp/data/hoeveelheid.dart';
import 'package:receptenapp/data/importeren.dart';

/// Een regel op (links, boven) met een geschatte breedte en een lettergrootte.
OcrRegel _r(String t, double l, double b, double r, double h, {double draai = 0}) {
  final vak = OcrDeel.vak(t, l, b, r, b + h);
  if (draai == 0) return OcrRegel(vak);
  final c = cos(draai), s = sin(draai);
  return OcrRegel(OcrDeel(t, [for (final p in vak.hoeken) Point(p.x * c - p.y * s, p.x * s + p.y * c)]));
}

/// Kookgids: keukengerei naast ingrediënten, daaronder de bereiding over de volle breedte.
List<OcrRegel> _pompoen({double draai = 0}) {
  OcrRegel r(String t, double l, double b, double re, double h) => _r(t, l, b, re, h, draai: draai);
  return [
    r('Winterboekje', 117, 30, 267, 22),
    r('RECEPTEN VOOR THUIS', 752, 8, 1076, 22),
    r('BIJGERECHTEN', 119, 114, 313, 22),
    r('Romige', 120, 148, 444, 50),
    r('pompoensoep/puree', 122, 208, 765, 55),
    // Zoals de tekstherkenning het geeft: niet in leesvolgorde.
    r('Benodigdheden', 161, 714, 349, 26),
    r('Ruime soeppan', 188, 766, 359, 26),
    r('Staafmixer (of blender)', 191, 812, 541, 26),
    r('Scherp mes en plank', 191, 862, 464, 26),
    r('Bereidingswijze', 131, 957, 318, 26),
    r('Was de pompoen en haal de pitten eruit. Snijd de pompoen in grove blokken (voor', 131, 1000, 1104, 26),
    r('soep) of juist in dunne plakken (voor puree).', 132, 1044, 744, 26),
    r('Ingrediënten', 633, 704, 785, 26),
    r('1 kg pompoen', 659, 754, 787, 26),
    r('75 ml room', 662, 802, 797, 26),
    r('2 eetlepels kerriepoeder (of meer)', 663, 849, 1052, 26),
    r('Bak het kerriepoeder kort in de pan en schep de blokken pompoen erdoor. Giet er', 134, 1102, 1084, 26),
    r('net genoeg bouillon bij: de blokken moeten half onder staan en niet helemaal', 135, 1146, 1042, 26),
    r('verdwijnen. Roer af en toe!', 136, 1190, 538, 26),
    r('Laat alles met de deksel op de pan op laag vuur koken, ongeveer l5 minuten', 139, 1248, 1039, 26),
    r('totdat de blokken zacht zijn. Maak de soep glad met de staafmixer. Voor puree', 140, 1290, 1066, 26),
    r('giet je het vocht eerst af en stamp je de plakken fijn. Schenk daarna de', 141, 1332, 1028, 26),
    r('room erbij en warm alles nog even door. Proef en voeg zout naar wens toe.', 143, 1374, 1056, 26),
    r('18', 146, 1510, 168, 20),
  ];
}

void _controleerPompoen(Concept c) {
  expect(c.naam, 'Romige pompoensoep/puree');
  expect(c.ingredienten.map((i) => '${hoeveelheidTekst(i)}|${i.naam}'), [
    '1 kg|pompoen',
    '75 ml|room',
    '2 eetlepels|kerriepoeder (of meer)',
  ]);
  expect(c.stappen, hasLength(3));
  expect(c.stappen[0], startsWith('Was de pompoen'));
  expect(c.stappen[0], endsWith('(voor soep) of juist in dunne plakken (voor puree).'));
  expect(c.stappen[1], endsWith('Roer af en toe!'));
  expect(c.stappen[2], endsWith('zout naar wens toe.'));
}

/// Kookboek: ingrediënten links, bereiding rechts, met icoontjes erboven.
List<OcrRegel> _chili({bool bolletjes = false, String kop = 'BEREIDINGSWIJZE'}) {
  final b = bolletjes ? '• ' : '';
  final links = [
    ('${b}t700 gram rundvlees', 310, 502),
    ('${b}2 rode uien', 309, 433),
    ('${b}3 tl tomatenpuree', 308, 490),
    ('${b}4 teentjes knoflook', 307, 505),
    ('${b}2–3 el sojasaus', 306, 506),
    ('${b}1 limoen', 305, 341),
    ('${b}zout en peper', 304, 448),
    ('${b}scheutje wittewijnazijn', 303, 553),
    ('${b}2 blikjes van 400 gram', 302, 537),
    ('afgespoelde zwarte bonen', 301, 578),
    ('${b}2 tl komijnzaad', 299, 424),
    ('${b}1 kaneelstokje', 298, 463),
    ('${b}2–3 el ahornsiroop', 297, 520),
    ('${b}flinke tl gedroogde Mexicaanse', 295, 579),
    ('kruidenmix', 294, 457),
    ('${b}beetje (volkoren)mais-', 293, 549),
    ('zetmeel', 292, 343),
  ];
  final rechts = [
    ('${b}Snijd het vlees in blokjes en meng met het zout en', 1155),
    ('2 theelepels komijnzaad', 983),
    ('${b}Hak de knoflook fijn en roer die samen met de', 1158),
    ('sojasaus los', 858),
    ('${b}Olie verhitten in de grote braadpan', 1097),
    ('${b}Bak het vlees in delen aan zodat het vocht niet', 1165),
    ("'blijft' staan", 763),
    ('${b}Roer de uien erdoor met een houten spatel,', 1160),
    ('een garde of een pollepel', 998),
    ('${b}Spoel de bonen af en laat ze in een vergiet', 1161),
    ('goed uitlekken boven de gootsteen (dan is het', 1154),
    ('schuim weg)', 761),
    ('${b}Rasp intussen de schil van de groene li-', 1150),
    ('moen boven de pan', 862),
    ('${b}Doe alles in de slowcooker', 997),
    ('${b}Laat de chili 5 uur op low staan', 1060),
  ];
  return [
    _r('Chili met zwarte bonen', 303, 290, 1028, 60),
    _r('15', 308, 484, 328, 16),
    _r('min', 301, 502, 333, 16),
    _r('5 uur', 375, 477, 420, 16),
    _r('low', 382, 496, 412, 16),
    _r('4', 469, 471, 480, 16),
    _r('INGREDIENTEN', 289, 652, 451, 30),
    _r(kop, 632, 630, 855, 32),
    // Afwisselend links en rechts, zoals bij gelijke hoogte kan gebeuren.
    for (var i = 0; i < links.length; i++) ...[
      _r(links[i].$1, links[i].$2.toDouble(), 706 + i * 27.5, links[i].$3.toDouble(), 22),
      if (i < rechts.length) _r(rechts[i].$1, 662, 694 + i * 29, rechts[i].$2.toDouble(), 24),
    ],
  ];
}

void _controleerChili(Concept c) {
  expect(c.naam, 'Chili met zwarte bonen');
  expect(c.personen, 4);
  expect(c.tijdSnijden, 15);
  expect(c.tijdKoken, 300);
  expect(c.ingredienten.map((i) => '${hoeveelheidTekst(i)}|${i.naam}'), [
    '700 gram|rundvlees',
    '2|rode uien',
    '3 tl|tomatenpuree',
    '4 teentjes|knoflook',
    '2½ el|sojasaus',
    '1|limoen',
    '|zout en peper',
    '|scheutje wittewijnazijn',
    '2 blikjes|van 400 gram afgespoelde zwarte bonen',
    '2 tl|komijnzaad',
    '1|kaneelstokje',
    '2½ el|ahornsiroop',
    '|flinke tl gedroogde Mexicaanse kruidenmix',
    '|beetje (volkoren)maiszetmeel',
  ]);
  expect(c.stappen, [
    'Snijd het vlees in blokjes en meng met het zout en 2 theelepels komijnzaad',
    'Hak de knoflook fijn en roer die samen met de sojasaus los',
    'Olie verhitten in de grote braadpan',
    "Bak het vlees in delen aan zodat het vocht niet 'blijft' staan",
    'Roer de uien erdoor met een houten spatel, een garde of een pollepel',
    'Spoel de bonen af en laat ze in een vergiet goed uitlekken boven de gootsteen (dan is het schuim weg)',
    'Rasp intussen de schil van de groene limoen boven de pan',
    'Doe alles in de slowcooker',
    'Laat de chili 5 uur op low staan',
  ]);
}

/// Echte uitvoer van de tekstherkenning; staat alleen lokaal (teksten uit een boek).
Concept _uitBestand(String naam) {
  OcrDeel deel(Map<String, dynamic> m) => OcrDeel(m['t'] as String, [
    for (final p in (m['h'] as List).cast<List<dynamic>>()) Point((p[0] as num).toDouble(), (p[1] as num).toDouble()),
  ]);
  final regels = (jsonDecode(File('test/voorbeelden/$naam').readAsStringSync()) as List).cast<Map<String, dynamic>>();
  return uitFoto([
    [
      for (final r in regels)
        OcrRegel(deel(r), [for (final w in (r['w'] as List).cast<Map<String, dynamic>>()) deel(w)]),
    ],
  ]);
}

Object? _zonder(String naam) => File('test/voorbeelden/$naam').existsSync() ? null : 'voorbeeld $naam ontbreekt';

void main() {
  test('echte foto: kookgids', skip: _zonder('foto_appelmoes.json'), () {
    final c = _uitBestand('foto_appelmoes.json');
    expect(c.naam, 'Zelfgemaakte appelmoes/appelcompote');
    expect(c.ingredienten.map((i) => i.naam), ['appels', 'water', 'kaneelsuiker (of meer)']);
    expect(c.stappen, hasLength(3));
    expect(c.stappen.last, contains('nog 15 minuten'));
  });

  test('echte foto: kookboek met twee kolommen', skip: _zonder('foto_gehakt.json'), () {
    final c = _uitBestand('foto_gehakt.json');
    expect(c.naam, 'Gehaktballetjes in tomatensaus');
    expect((c.tijdSnijden, c.tijdKoken), (15, 300));
    expect(c.ingredienten, hasLength(14));
    expect(c.ingredienten.first.hoeveelheid, 800);
    expect(c.ingredienten.last.naam, 'beetje (kruiden)paneermeel');
    expect(c.stappen, hasLength(13));
    expect(c.stappen[6], endsWith('gehaktballetjes de uien'));
    expect(c.stappen.last, startsWith('Saus eventueel'));
  });

  test('keukengerei, ingrediënten en bereiding uit elkaar houden', () => _controleerPompoen(uitFoto([_pompoen()])));

  test('scheve en gekantelde foto', () {
    _controleerPompoen(uitFoto([_pompoen(draai: 0.08)]));
    _controleerPompoen(uitFoto([_pompoen(draai: -0.08)]));
    _controleerPompoen(uitFoto([_pompoen(draai: pi / 2)]));
  });

  test('twee kolommen naast elkaar', () => _controleerChili(uitFoto([_chili()])));
  test('twee kolommen, met bolletjes', () => _controleerChili(uitFoto([_chili(bolletjes: true)])));
  test('kopje verkeerd gelezen', () => _controleerChili(uitFoto([_chili(kop: 'BEREIDINGSWUZE')])));

  test('regel die over twee kolommen loopt, wordt gesplitst', () {
    OcrRegel twee(String a, String b, double y) => OcrRegel(OcrDeel.vak('$a $b', 100, y, 700, y + 20), [
      OcrDeel.vak(a, 100, y, 200, y + 20),
      OcrDeel.vak(b, 400, y, 700, y + 20),
    ]);
    final c = uitFoto([
      [
        _r('Pannenkoeken', 100, 0, 400, 40),
        twee('Ingrediënten', 'Bereiding', 100),
        twee('250 g bloem', 'Klop alles door elkaar.', 140),
        twee('2 eieren', 'Bak ze in de pan.', 170),
      ],
    ]);
    expect(c.ingredienten.map((i) => i.naam), ['bloem', 'eieren']);
    expect(c.stappen, ['Klop alles door elkaar.', 'Bak ze in de pan.']);
  });

  test('bereiding loopt door op de volgende pagina', () {
    final c = uitFoto([
      [
        _r('Soep', 100, 0, 250, 40),
        _r('Ingrediënten', 100, 100, 250, 20),
        _r('1 ui', 100, 130, 150, 20),
        _r('Bereiding', 100, 180, 220, 20),
        _r('1. Snipper de ui.', 100, 210, 300, 20),
      ],
      [_r('2. Kook de soep gaar.', 100, 50, 330, 20)],
    ]);
    expect(c.ingredienten, hasLength(1));
    expect(c.stappen, ['Snipper de ui.', 'Kook de soep gaar.']);
  });

  test('zonder kopjes en lege foto', () {
    final c = uitFoto([
      [
        _r('Snelle pasta', 100, 0, 400, 40),
        _r('400 g tomaten', 100, 80, 260, 20),
        _r('1 ui', 100, 110, 150, 20),
        _r('Snipper de ui en bak hem glazig in een beetje olie.', 100, 170, 700, 20),
      ],
    ]);
    expect(c.naam, 'Snelle pasta');
    expect(c.ingredienten, hasLength(2));
    expect(c.stappen, hasLength(1));
    expect(uitFoto([[]]).leeg, isTrue);
  });
}
