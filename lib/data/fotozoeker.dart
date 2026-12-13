/// Passende foto's bij een gerecht zoeken op Pixabay (gratis foto's die je mag gebruiken).
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../versie.dart';
import 'models.dart';

class FotoTreffer {
  const FotoTreffer({
    required this.id,
    required this.klein,
    required this.groot,
    required this.fotograaf,
    required this.pagina,
    required this.tags,
    this.score = 0,
  });

  final int id;

  /// Kleine versie (voor de keuzelijst).
  final String klein;

  /// Grote versie (die wordt bewaard).
  final String groot;
  final String fotograaf;
  final String pagina;
  final List<String> tags;
  final int score;

  FotoTreffer metScore(int s) =>
      FotoTreffer(id: id, klein: klein, groot: groot, fotograaf: fotograaf, pagina: pagina, tags: tags, score: s);

  factory FotoTreffer.uitJson(Map<String, Object?> j) => FotoTreffer(
    id: j['id'] as int,
    klein: (j['webformatURL'] as String).replaceFirst('_640', '_340'),
    groot: (j['largeImageURL'] ?? j['webformatURL']) as String,
    fotograaf: j['user'] as String? ?? '',
    pagina: j['pageURL'] as String? ?? '',
    tags: [for (final t in (j['tags'] as String? ?? '').split(',')) t.trim().toLowerCase()],
  );
}

/// Van wie de foto is, voor de vermelding onder de foto.
class FotoBron {
  const FotoBron({required this.fotograaf, required this.pagina});
  final String fotograaf;
  final String pagina;

  Map<String, Object?> toJson() => {'fotograaf': fotograaf, 'pagina': pagina};
  factory FotoBron.fromJson(Map<String, Object?> j) =>
      FotoBron(fotograaf: j['fotograaf'] as String? ?? '', pagina: j['pagina'] as String? ?? '');
}

const _stopwoorden = {'met', 'en', 'de', 'het', 'een', 'van', 'in', 'op', 'uit', 'à', 'la', 'le', 'al', 'alla', 'of'};
final _mensen = RegExp(r'\b(vrouw|man|mens|mensen|stel|paar|persoon|meisje|jongen|kind|familie)\b');
final _geenGerecht = RegExp(r'\b(achtergrond|kopieer ruimte|mockup|ingrediënten|boodschappen|markt)\b');

List<String> _woorden(String tekst) => [
  for (final w in tekst.toLowerCase().split(RegExp(r'[^a-zà-ÿ0-9]+')))
    if (w.length > 1 && !_stopwoorden.contains(w)) w,
];

/// Hoe goed past een foto bij de zoekterm? Hoger is beter.
int fotoScore(FotoTreffer f, String zoekterm) {
  final term = zoekterm.trim().toLowerCase();
  var s = f.tags.contains(term) ? 10 : 0;
  for (final w in _woorden(term)) {
    if (f.tags.any((t) => t.split(' ').contains(w))) {
      s += 3;
    } else if (f.tags.any((t) => t.contains(w))) {
      s += 1;
    }
  }
  final alleTags = f.tags.join(', ');
  if (_mensen.hasMatch(alleTags)) s -= 4;
  if (_geenGerecht.hasMatch(alleTags)) s -= 2;
  return s;
}

/// Sorteert op score; bij gelijke score blijft de volgorde van Pixabay.
List<FotoTreffer> rangschik(List<FotoTreffer> treffers, String zoekterm) {
  final met = [for (var i = 0; i < treffers.length; i++) (i, treffers[i].metScore(fotoScore(treffers[i], zoekterm)))];
  met.sort((a, b) => b.$2.score != a.$2.score ? b.$2.score - a.$2.score : a.$1 - b.$1);
  return [for (final (_, t) in met) t];
}

/// Basisingrediënten die niets zeggen over hoe een gerecht eruitziet.
const _basis = {
  'olie',
  'olijfolie',
  'zonnebloemolie',
  'boter',
  'margarine',
  'zout',
  'peper',
  'water',
  'knoflook',
  'ui',
  'uien',
  'suiker',
  'bloem',
  'melk',
  'azijn',
  'bouillon',
  'bouillonblokje',
  'kruiden',
  'paprikapoeder',
  'oregano',
  'basilicum',
  'peterselie',
  'tijm',
  'citroensap',
  'mosterd',
  'honing',
  'bakpoeder',
  'room',
  'kaas',
  'ei',
  'eieren',
};

/// Een tweede zoekterm als de naam niets goeds oplevert: soort gerecht plus
/// twee kenmerkende ingrediënten.
String reserveZoekterm(Recipe r, String? soortNaam) {
  final delen = <String>[if (soortNaam != null) soortNaam.toLowerCase()];
  for (final i in r.ingredienten) {
    final woorden = _woorden(i.naam.split(',').first);
    if (woorden.isEmpty) continue;
    final kern = woorden.last;
    if (_basis.contains(kern) || delen.contains(kern)) continue;
    delen.add(kern);
    if (delen.length >= (soortNaam == null ? 2 : 3)) break;
  }
  return delen.join(' ');
}

class FotoZoeker {
  FotoZoeker({http.Client? client, this.sleutel = pixabaySleutel}) : _client = client ?? http.Client();

  final http.Client _client;
  final String sleutel;

  /// Pixabay vraagt zoekresultaten 24 uur te bewaren in plaats van opnieuw te vragen.
  final _cache = <String, (DateTime, List<FotoTreffer>)>{};

  Future<List<FotoTreffer>> zoek(String zoekterm) async {
    final term = zoekterm.trim().toLowerCase();
    if (term.isEmpty) return [];
    final bewaard = _cache[term];
    if (bewaard != null && DateTime.now().difference(bewaard.$1).inHours < 24) return bewaard.$2;
    final url = Uri.https('pixabay.com', '/api/', {
      'key': sleutel,
      'q': term,
      'lang': 'nl',
      'image_type': 'photo',
      'category': 'food',
      'safesearch': 'true',
      'per_page': '30',
    });
    final antwoord = await _client.get(url).timeout(const Duration(seconds: 15));
    if (antwoord.statusCode != 200) throw Exception('Pixabay ${antwoord.statusCode}');
    final json = jsonDecode(antwoord.body) as Map<String, Object?>;
    final treffers = rangschik([
      for (final h in (json['hits'] as List? ?? const [])) FotoTreffer.uitJson((h as Map).cast<String, Object?>()),
    ], term);
    _cache[term] = (DateTime.now(), treffers);
    return treffers;
  }

  /// De best passende foto bij een recept, of null.
  Future<FotoTreffer?> besteVoor(Recipe r, {String? soortNaam}) async {
    final eerst = await zoek(r.naam);
    var beste = eerst.firstOrNull;
    final nodig = 3 * _woorden(r.naam).length.clamp(1, 2);
    if (beste == null || beste.score < nodig) {
      final reserve = reserveZoekterm(r, soortNaam);
      if (reserve.isNotEmpty && reserve != r.naam.toLowerCase()) {
        final tweede = (await zoek(reserve)).firstOrNull;
        if (tweede != null && (beste == null || tweede.score >= beste.score)) beste = tweede;
      }
    }
    return beste;
  }

  Future<Uint8List> download(FotoTreffer t) async {
    final antwoord = await _client.get(Uri.parse(t.groot)).timeout(const Duration(seconds: 30));
    if (antwoord.statusCode != 200) throw Exception('Foto ${antwoord.statusCode}');
    return antwoord.bodyBytes;
  }
}
