part of 'importeren.dart';

// ---------------------------------------------------------------------------
// Foto van een recept: tekst met de plek op de bladzijde
// ---------------------------------------------------------------------------
//
// In een kookboek staan ingrediënten en bereiding vaak naast elkaar. Alleen de
// tekst achter elkaar plakken gooit die dan door elkaar. Daarom kijkt de app waar
// elke regel staat: onder welk kopje, in welke kolom, en welke regels bij elkaar horen.

/// Een woord of regel met de vier hoekpunten, met de klok mee vanaf linksboven
/// (gezien in de leesrichting van de tekst).
class OcrDeel {
  const OcrDeel(this.tekst, this.hoeken);

  OcrDeel.vak(this.tekst, double links, double boven, double rechts, double onder)
    : hoeken = [Point(links, boven), Point(rechts, boven), Point(rechts, onder), Point(links, onder)];

  final String tekst;
  final List<Point<double>> hoeken;
}

/// Een regel zoals de tekstherkenning hem geeft, met de losse woorden.
class OcrRegel {
  const OcrRegel(this.geheel, [this.woorden = const []]);
  final OcrDeel geheel;
  final List<OcrDeel> woorden;
}

/// Een regel op de rechtgezette bladzijde.
class _Regel {
  _Regel(this.tekst, this.links, this.boven, this.rechts, this.onder, this.eersteWoord);
  final String tekst;
  final double links, boven, rechts, onder;

  /// Breedte van het eerste woord.
  final double eersteWoord;

  double get hoogte => onder - boven;
  double get midden => (boven + onder) / 2;
}

enum _Deel { ingredienten, bereiding, overig }

class _Kop {
  _Kop(this.soort, this.regel);
  final _Deel soort;
  final _Regel regel;
  final regels = <_Regel>[];
}

/// Welk kopje is dit? Vergeeft leesfouten als "lngrediënten" en "BEREIDINGSWUZE".
_Deel? _kopSoort(String tekst) {
  final t = tekst.trim().replaceFirst(_opsomming, '');
  if (t.split(RegExp(r'\s+')).length > 5 || RegExp(r'[.,;]$').hasMatch(t)) return null;
  final kaal = t
      .toLowerCase()
      .replaceAll(RegExp('[éèëê]'), 'e')
      .replaceFirst(RegExp(r'^[l1|]n'), 'in')
      .replaceAll(RegExp(r'[^a-z ]'), '');
  if (kaal.contains('tijd') || RegExp(r'\d+\s*(min|uur)').hasMatch(t)) return null;
  if (RegExp(r'^(in?gredi|boodschappen|wat heb je nodig|(dit )?heb je nodig|je hebt nodig|nodig$)').hasMatch(kaal)) {
    return _Deel.ingredienten;
  }
  if (RegExp(r'^(be?reidin|zo maak je|zo doe je|aan de slag$|werkwi?|instructi|stappen|method|directions|preparation)')
      .hasMatch(kaal)) {
    return _Deel.bereiding;
  }
  if (RegExp(
    r'^(benodigd|keukengerei|materiaal|tips?$|tip van|variatie|voedingswaarde|lekker met|serveertip|bewaartip|weetje)',
  ).hasMatch(kaal)) {
    return _Deel.overig;
  }
  return null;
}

/// Herstelt leesfouten die vaak voorkomen: "l5 minuten", "t800 gram" (±) en "zOut".
String _leesfouten(String t) => t
    .trim()
    .replaceAllMapped(RegExp(r'(^|\s)[lI|](?=\d)'), (m) => '${m[1]}1')
    .replaceFirstMapped(RegExp(r'^([-•*·.]?\s*)[t+±](?=\d{2,})'), (m) => m[1]!)
    .replaceAllMapped(RegExp(r'\b[a-z]+O[a-z]+\b'), (m) => m[0]!.toLowerCase());

double _mediaan(Iterable<double> waarden, [double anders = 0]) {
  final l = waarden.toList()..sort();
  return l.isEmpty ? anders : l[l.length ~/ 2];
}

/// Zet een scheve of gedraaide foto recht en splitst regels die over twee kolommen lopen.
List<_Regel> _rechtgezet(List<OcrRegel> ruw) {
  final bruikbaar = ruw.where((r) => r.geheel.tekst.trim().isNotEmpty && r.geheel.hoeken.length == 4).toList();
  if (bruikbaar.isEmpty) return [];
  // Richting van de tekst: het gemiddelde, waarbij lange regels zwaarder tellen.
  var dx = 0.0, dy = 0.0;
  for (final r in bruikbaar) {
    final h = r.geheel.hoeken;
    dx += h[1].x - h[0].x;
    dy += h[1].y - h[0].y;
  }
  final hoek = -atan2(dy, dx);
  final c = cos(hoek), s = sin(hoek);
  ({double l, double b, double r, double o}) vak(OcrDeel d) {
    final p = [for (final h in d.hoeken) Point(h.x * c - h.y * s, h.x * s + h.y * c)];
    return (l: (p[0].x + p[3].x) / 2, b: (p[0].y + p[1].y) / 2, r: (p[1].x + p[2].x) / 2, o: (p[2].y + p[3].y) / 2);
  }

  final uit = <_Regel>[];
  for (final r in bruikbaar) {
    if (r.woorden.any((w) => w.hoeken.length != 4) || r.woorden.isEmpty) {
      final v = vak(r.geheel);
      final eerste = r.geheel.tekst.trim().split(RegExp(r'\s+')).first.length / r.geheel.tekst.trim().length;
      uit.add(_Regel(_leesfouten(r.geheel.tekst), v.l, v.b, v.r, v.o, (v.r - v.l) * eerste));
      continue;
    }
    final woorden = [for (final w in r.woorden) (tekst: w.tekst, vak: vak(w))];
    final hoogte = _mediaan(woorden.map((w) => w.vak.o - w.vak.b));
    var begin = 0;
    for (var i = 1; i <= woorden.length; i++) {
      if (i < woorden.length && woorden[i].vak.l - woorden[i - 1].vak.r < hoogte * 2) continue;
      final deel = woorden.sublist(begin, i);
      final eerste = deel.firstWhere((w) => w.tekst.length > 1, orElse: () => deel.first).vak;
      uit.add(
        _Regel(
          // De hele regel houdt het afbreekstreepje, de losse woorden niet altijd.
          _leesfouten(deel.length == woorden.length ? r.geheel.tekst : deel.map((w) => w.tekst).join(' ')),
          deel.first.vak.l,
          deel.map((w) => w.vak.b).reduce(min),
          deel.last.vak.r,
          deel.map((w) => w.vak.o).reduce(max),
          eerste.r - eerste.l,
        ),
      );
      begin = i;
    }
  }
  return uit;
}

/// Verdeelt regels die in kolommen naast elkaar staan, van links naar rechts.
List<List<_Regel>> _kolommen(List<_Regel> regels) {
  if (regels.length < 4) return [regels];
  final opLinks = [...regels]..sort((a, b) => a.links.compareTo(b.links));
  final hoogte = _mediaan(regels.map((r) => r.hoogte));
  var rechts = opLinks.first.rechts;
  for (var i = 1; i < opLinks.length; i++) {
    if (opLinks[i].links - rechts > hoogte * 0.8 && i >= 2 && opLinks.length - i >= 2) {
      final a = opLinks.sublist(0, i), b = opLinks.sublist(i);
      // Alleen kolommen als ze echt naast elkaar staan.
      final overlap =
          min(a.map((r) => r.onder).reduce(max), b.map((r) => r.onder).reduce(max)) -
          max(a.map((r) => r.boven).reduce(min), b.map((r) => r.boven).reduce(min));
      if (overlap > hoogte) return [a, ..._kolommen(b)];
    }
    rechts = max(rechts, opLinks[i].rechts);
  }
  return [regels];
}

final _bolletje = RegExp(r'^[-•*·∙●○◦▪°.–>]+\s*(?=\S)');

/// Woorden waarmee een nieuw ingrediënt zonder getal vaak begint.
final _losseHoeveelheid = RegExp(
  r'^(±|ca\.?\s|circa|snuf|scheut|beetje|handje|handvol|klont|flinke?\b|paar\b|wat\b|eventueel|evt\b|halve?\b|een\b|mespunt|takje|verse?\b|peper\b|zout\b|olie\b|olijfolie\b)',
  caseSensitive: false,
);

bool _nieuwIngredient(String t) => _begintMetGetal.hasMatch(t) || _losseHoeveelheid.hasMatch(t);

/// Voegt regels samen die bij hetzelfde ingrediënt of dezelfde stap horen.
List<String> _samengevoegd(List<_Regel> regels, {required bool ingredienten}) {
  final uit = <String>[];
  for (final kolom in _kolommen(regels)) {
    final l = [...kolom]..sort((a, b) => a.midden.compareTo(b.midden));
    // Een los gelezen bolletje of nummer hoort bij de regel ernaast.
    final rij = <_Regel>[];
    for (final r in l) {
      final vorige = rij.lastOrNull;
      if (vorige != null && (r.midden - vorige.midden).abs() < min(r.hoogte, vorige.hoogte) * 0.5) {
        final (a, b) = vorige.links <= r.links ? (vorige, r) : (r, vorige);
        rij.last = _Regel(
          '${a.tekst} ${b.tekst}',
          a.links,
          min(a.boven, b.boven),
          b.rechts,
          max(a.onder, b.onder),
          a.tekst.length > 2 ? a.eersteWoord : b.eersteWoord,
        );
      } else {
        rij.add(r);
      }
    }
    rij.removeWhere((r) => !RegExp(r'[A-Za-zÀ-ÿ]{2}').hasMatch(r.tekst));
    if (rij.isEmpty) continue;

    final rechterkant = rij.map((r) => r.rechts).reduce(max);
    final breedte = rechterkant - rij.map((r) => r.links).reduce(min);
    final afstanden = [for (var i = 1; i < rij.length; i++) rij[i].midden - rij[i - 1].midden];
    // De gewone regelafstand: bij gelijkmatige tekst de mediaan, bij alinea's een kleine.
    final gesorteerd = [...afstanden]..sort();
    final regelafstand = gesorteerd.isEmpty ? 0.0 : gesorteerd[gesorteerd.length ~/ 3];
    final bolletjes = rij.where((r) => _bolletje.hasMatch(r.tekst)).length;

    // Elke regel een hele zin: dan is elke regel een stap.
    final zinPerRegel = rij.every((r) => RegExp(r'^\W*[A-ZÀ-Þ0-9].*[.!]$').hasMatch(r.tekst));

    // Bolletjes worden vaak maar half gelezen; alleen op vertrouwen als ze er bijna overal staan.
    final hoofdletters = rij.where((r) => RegExp(r'^\W*[A-ZÀ-Þ]').hasMatch(r.tekst)).length;
    final alleBolletjes = bolletjes > 0 && bolletjes >= hoofdletters * 0.8;

    var begin = true;
    for (var i = 0; i < rij.length; i++) {
      final r = rij[i];
      final bol = _bolletje.hasMatch(r.tekst);
      final t = r.tekst.replaceFirst(_bolletje, '');
      var nieuw = begin || bol || _genummerd.hasMatch(t);
      if (!nieuw) {
        final v = rij[i - 1];
        final woord = r.hoogte * 0.3 + r.eersteWoord;
        final pasteNog = v.rechts + woord < rechterkant;
        final ruimte = r.midden - v.midden > regelafstand * 1.3;
        final kleineLetter = RegExp(r'^[a-zà-ÿ(]').hasMatch(t);
        if (uit.last.endsWith('-') && kleineLetter) {
          nieuw = false;
        } else if (ingredienten) {
          nieuw = ruimte || pasteNog || _nieuwIngredient(t);
          // Staan er bijna overal bolletjes, dan is een regel zonder bolletje een vervolg.
          if (bolletjes >= 3 && bolletjes > rij.length * 0.6 && !_nieuwIngredient(t)) nieuw = false;
        } else if (!kleineLetter) {
          final hoofdletter = RegExp(r'^[A-ZÀ-Þ]').hasMatch(t);
          final puntEinde = RegExp(r'[.!?:]$').hasMatch(v.tekst);
          nieuw =
              ruimte ||
              zinPerRegel ||
              (hoofdletter && pasteNog && rechterkant - v.rechts > breedte * 0.25) ||
              (hoofdletter &&
                  !puntEinde &&
                  !alleBolletjes &&
                  !RegExp(r'[,]$|\b(de|het|een|met|van|en|in)$').hasMatch(v.tekst));
        } else {
          nieuw = false;
        }
      }
      begin = false;
      if (nieuw) {
        uit.add(t);
      } else if (uit.last.endsWith('-') && RegExp(r'^[a-zà-ÿ]').hasMatch(t)) {
        uit.last = uit.last.substring(0, uit.last.length - 1) + t;
      } else {
        uit.last = '${uit.last} $t';
      }
    }
  }
  return uit;
}

/// Onder welk kopje staat deze regel? Het kopje dat erboven staat en in dezelfde kolom.
_Kop? _kopBoven(_Regel r, List<_Kop> koppen, double speling) {
  double verschil(_Kop k) {
    final m = (k.regel.links + k.regel.rechts) / 2;
    return m >= r.links && m <= r.rechts ? 0 : (k.regel.links - r.links).abs();
  }

  final boven = koppen.where((k) => k.regel.midden < r.midden - min(k.regel.hoogte, r.hoogte) * 0.4).toList()
    ..sort((a, b) => b.regel.midden.compareTo(a.regel.midden));
  if (boven.isEmpty) return null;
  final beste = boven.map(verschil).reduce(min);
  final kop = boven.firstWhere((k) => verschil(k) <= beste + speling);
  // Lang niets meer onder dat kopje, en er staat intussen een ander kopje? Dan is het dat andere.
  final laatste = kop.regels.lastOrNull ?? kop.regel;
  if (kop != boven.first && boven.first.regel.midden > laatste.midden && r.boven - laatste.onder > r.hoogte * 4) {
    return boven.first;
  }
  return kop;
}

/// De naam: de grootste letters boven de kopjes, eventueel over meer regels.
String _naamUit(List<_Regel> regels) {
  final kan = regels
      .where((r) => RegExp(r'[A-Za-zÀ-ÿ]{3}').hasMatch(r.tekst) && r.tekst.length <= 80 && _kopSoort(r.tekst) == null)
      .toList();
  if (kan.isEmpty) return '';
  final grootste = kan.reduce((a, b) => b.hoogte > a.hoogte ? b : a);
  final delen = kan.where((r) => r.hoogte > grootste.hoogte * 0.7).toList()
    ..sort((a, b) => a.midden.compareTo(b.midden));
  final start = delen.indexOf(grootste);
  var van = start, tot = start;
  bool aansluitend(_Regel a, _Regel b) => b.boven - a.onder < grootste.hoogte;
  while (van > 0 && aansluitend(delen[van - 1], delen[van])) {
    van--;
  }
  while (tot < delen.length - 1 && aansluitend(delen[tot], delen[tot + 1])) {
    tot++;
  }
  return _netteNaam(delen.sublist(van, tot + 1).map((r) => r.tekst).join(' '));
}

/// Tijden en personen boven het recept, ook als het getal boven het woord staat
/// (zoals bij icoontjes: "15" met daaronder "min").
void _kenmerkenUit(List<_Regel> regels, Concept c) {
  final l = [...regels]..sort((a, b) => a.midden.compareTo(b.midden));
  final gebruikt = <_Regel>{};
  final tijden = <_Regel>[];
  void tijd(String t, _Regel r) {
    tijden.add(r);
    final min = _minutenUitTekst(t);
    if (min <= 0) return;
    // De eerste korte tijd is het voorbereiden, een tijd in uren is het garen.
    if (RegExp(r'\d\s*uur').hasMatch(t) || c.tijdSnijden > 0) {
      if (c.tijdKoken == 0) c.tijdKoken = min;
    } else {
      c.tijdSnijden = min;
    }
  }

  for (final r in l) {
    if (gebruikt.contains(r) || _leesKenmerken(r.tekst, c)) continue;
    final t = r.tekst.toLowerCase();
    if (RegExp(r'^\d+([.,]\d+)?\s*(min|uur)').hasMatch(t) && t.length < 25) {
      tijd(t, r);
    } else if (RegExp(r'^\d+([.,]\d+)?$').hasMatch(t)) {
      final onder = l
          .where(
            (o) =>
                o.boven > r.midden &&
                o.boven - r.onder < r.hoogte * 1.5 &&
                o.links < r.rechts + r.hoogte &&
                o.rechts > r.links - r.hoogte &&
                RegExp(r'^(min|uur|pers)').hasMatch(o.tekst.toLowerCase()),
          )
          .firstOrNull;
      if (onder == null) continue;
      gebruikt.add(onder);
      if (onder.tekst.toLowerCase().startsWith('pers')) {
        c.personen ??= int.tryParse(t);
      } else {
        tijd('$t ${onder.tekst.toLowerCase()}', r);
      }
    }
  }
  // Een los getal naast de tijden is het aantal personen (bij een icoontje van poppetjes).
  if (c.personen == null && tijden.isNotEmpty) {
    for (final r in l) {
      final n = int.tryParse(r.tekst);
      if (n != null && n >= 1 && n <= 12 && tijden.any((t) => t != r && (t.midden - r.midden).abs() < r.hoogte * 2.5)) {
        c.personen = n;
        break;
      }
    }
  }
}

/// Leest een recept van een of meer foto's of pagina's, aan de hand van de indeling.
Concept uitFoto(List<List<OcrRegel>> paginas) {
  // De pagina's onder elkaar leggen.
  final regels = <_Regel>[];
  for (final pagina in paginas) {
    final p = _rechtgezet(pagina);
    if (p.isEmpty) continue;
    final onder = regels.isEmpty ? 0.0 : regels.map((r) => r.onder).reduce(max);
    final schuif = onder - p.map((r) => r.boven).reduce(min) + (regels.isEmpty ? 0 : p.first.hoogte);
    regels.addAll([
      for (final r in p) _Regel(r.tekst, r.links, r.boven + schuif, r.rechts, r.onder + schuif, r.eersteWoord),
    ]);
  }
  if (regels.isEmpty) return Concept();
  regels.sort((a, b) => a.midden.compareTo(b.midden));

  final koppen = <_Kop>[];
  for (final r in regels) {
    final soort = _kopSoort(r.tekst);
    if (soort != null) koppen.add(_Kop(soort, r));
  }
  // "Benodigdheden" is meestal de pannen en messen, maar zonder "Ingrediënten" zijn dat de ingrediënten.
  if (!koppen.any((k) => k.soort == _Deel.ingredienten)) {
    final i = koppen.indexWhere((k) => k.regel.tekst.toLowerCase().contains('benodigd'));
    if (i >= 0) koppen[i] = _Kop(_Deel.ingredienten, koppen[i].regel);
  }
  final heeftIngredienten = koppen.any((k) => k.soort == _Deel.ingredienten);
  final heeftBereiding = koppen.any((k) => k.soort == _Deel.bereiding);

  // Zonder kopjes: kolom voor kolom lezen en per regel gokken.
  if (!heeftIngredienten && !heeftBereiding) {
    final naam = _naamUit(regels);
    final c = uitTekst([for (final k in _kolommen(regels)) ..._samengevoegd(k, ingredienten: true)].join('\n'));
    if (naam.isNotEmpty) c.naam = naam;
    return c;
  }

  final hoogte = _mediaan(regels.map((r) => r.hoogte));
  final kopRegels = {for (final k in koppen) k.regel};
  final los = <_Regel>[];
  for (final r in regels) {
    if (kopRegels.contains(r)) continue;
    final kop = _kopBoven(r, koppen, hoogte * 3);
    (kop?.regels ?? los).add(r);
  }

  final c = Concept();
  _kenmerkenUit(los, c);
  c.naam = _naamUit(los);
  for (final k in koppen) {
    switch (k.soort) {
      case _Deel.ingredienten:
        _leesKenmerken(k.regel.tekst, c);
        for (final i in _samengevoegd(k.regels, ingredienten: true)) {
          if (_leesKenmerken(i, c)) continue;
          if (i.endsWith(':') && !_begintMetGetal.hasMatch(i)) continue;
          // Zonder kopje "Bereiding" staan de stappen er soms gewoon onder.
          final woorden = i.split(RegExp(r'\s+')).length;
          if (!heeftBereiding && (woorden > 12 || (woorden > 6 && i.endsWith('.')))) {
            c.stappen.add(i.replaceFirst(_genummerd, ''));
          } else {
            c.ingredienten.add(leesIngredientRegel(i.replaceFirst(RegExp(r'^[Il|]\s+(?=[a-z])'), '1 ')));
          }
        }
      case _Deel.bereiding:
        for (final s in _samengevoegd(k.regels, ingredienten: false)) {
          final t = s.replaceFirst(_genummerd, '').trim();
          if (t.isNotEmpty) c.stappen.add(t);
        }
      case _Deel.overig:
        break;
    }
  }
  // Geen kopje "Ingrediënten": wat er verder als ingrediënt uitziet.
  if (!heeftIngredienten) {
    for (final i in _samengevoegd(los, ingredienten: true)) {
      if (_lijktIngredient(i) && RegExp(r'[a-z]{2}').hasMatch(i)) c.ingredienten.add(leesIngredientRegel(i));
    }
  }
  return c;
}
