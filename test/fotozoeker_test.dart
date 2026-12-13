import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:receptenapp/app_state.dart';
import 'package:receptenapp/data/fotozoeker.dart';
import 'package:receptenapp/data/models.dart';
import 'package:sembast/sembast_memory.dart';

Map<String, Object?> _hit(int id, String tags, {String user = 'iemand'}) => {
  'id': id,
  'tags': tags,
  'user': user,
  'pageURL': 'https://pixabay.com/photos/$id',
  'webformatURL': 'https://cdn.pixabay.com/${id}_640.jpg',
  'largeImageURL': 'https://cdn.pixabay.com/${id}_1280.jpg',
};

FotoTreffer _t(String tags) => FotoTreffer.uitJson(_hit(1, tags));

/// Nep-Pixabay: geeft per zoekterm vaste treffers en telt de vragen.
class _Nep {
  final vragen = <String>[];
  final antwoorden = <String, List<Map<String, Object?>>>{};

  http.Client get client => MockClient((req) async {
    if (req.url.host == 'pixabay.com') {
      final q = req.url.queryParameters['q']!;
      vragen.add(q);
      expect(req.url.queryParameters['lang'], 'nl');
      return http.Response(jsonEncode({'totalHits': 1, 'hits': antwoorden[q] ?? []}), 200);
    }
    return http.Response.bytes([1, 2, 3], 200);
  });
}

void main() {
  test('score: hele naam als tag telt zwaar, mensen op de foto tellen tegen', () {
    expect(fotoScore(_t('hamburger, pulled pork, bbq'), 'pulled pork'), greaterThan(10));
    expect(fotoScore(_t('pasta, vrouw, keuken'), 'pasta'), lessThan(fotoScore(_t('pasta, tomaat'), 'pasta')));
    expect(fotoScore(_t('ravioli, gebakje'), 'pasta puttanesca'), 0);
  });

  test('rangschikken: beste eerst, gelijke score houdt de volgorde van Pixabay', () {
    final lijst = rangschik([
      FotoTreffer.uitJson(_hit(1, 'taco, burrito')),
      FotoTreffer.uitJson(_hit(2, 'broodje, varkensvlees')),
      FotoTreffer.uitJson(_hit(3, 'pulled pork, burger')),
      FotoTreffer.uitJson(_hit(4, 'burrito')),
    ], 'pulled pork');
    expect(lijst.map((t) => t.id), [3, 1, 2, 4]);
  });

  test('reservezoekterm: soort gerecht plus kenmerkende ingrediënten, geen olie of zout', () {
    final r = Recipe(
      naam: 'Pasta puttanesca',
      categorieId: 'hoofd',
      ingredienten: const [
        Ingredient(naam: 'olijfolie'),
        Ingredient(naam: 'spaghetti'),
        Ingredient(naam: 'knoflook'),
        Ingredient(naam: 'zwarte olijven'),
        Ingredient(naam: 'ansjovis, uitgelekt'),
        Ingredient(naam: 'zout'),
      ],
    );
    expect(reserveZoekterm(r, 'Pasta'), 'pasta spaghetti olijven');
    expect(reserveZoekterm(r, null), 'spaghetti olijven');
  });

  test('zoeken onthoudt resultaten 24 uur', () async {
    final nep = _Nep()..antwoorden['pannenkoeken'] = [_hit(1, 'pannenkoeken')];
    final z = FotoZoeker(client: nep.client, sleutel: 'test');
    await z.zoek('Pannenkoeken');
    await z.zoek('pannenkoeken ');
    expect(nep.vragen, ['pannenkoeken']);
  });

  test('nieuw recept krijgt een foto met fotograaf; valt terug op ingrediënten', () async {
    final nep = _Nep()
      ..antwoorden['pasta puttanesca'] = [_hit(1, 'ravioli, gebakje')]
      ..antwoorden['spaghetti olijven'] = [_hit(2, 'spaghetti, olijven, tomaat', user: 'RitaE')];
    final db = await newDatabaseFactoryMemory().openDatabase('foto.db');
    final s = AppState(
      db,
      fotoZoeker: FotoZoeker(client: nep.client, sleutel: 'test'),
    );
    await s.laad();
    final r = Recipe(
      naam: 'Pasta puttanesca',
      categorieId: 'bestaat-niet',
      ingredienten: const [
        Ingredient(naam: 'spaghetti'),
        Ingredient(naam: 'olijven'),
      ],
    );
    await s.bewaar(r);
    expect(await s.zoekFotoVoor(r.id), isTrue);
    expect(s.foto(r.id), Uint8List.fromList([1, 2, 3]));
    expect(s.fotoBronnen[r.id]?.fotograaf, 'RitaE');

    // Blijft bewaard na opnieuw laden.
    final s2 = AppState(db);
    await s2.laad();
    expect(s2.fotoBronnen[r.id]?.fotograaf, 'RitaE');

    // Een eigen foto haalt de vermelding weg; zoeken doet dan niets meer.
    await s.zetFoto(r.id, Uint8List.fromList([9]));
    expect(s.fotoBronnen[r.id], isNull);
    expect(await s.zoekFotoVoor(r.id), isFalse);
  });

  test('alle recepten zonder foto in één keer; fouten stoppen de rest niet', () async {
    final nep = _Nep()..antwoorden['soep'] = [_hit(1, 'soep')];
    final db = await newDatabaseFactoryMemory().openDatabase('fotos-alle.db');
    final s = AppState(
      db,
      fotoZoeker: FotoZoeker(client: nep.client, sleutel: 'test'),
    );
    await s.laad();
    await s.bewaar(Recipe(naam: 'Soep', categorieId: 'x'));
    await s.bewaar(Recipe(naam: 'Niets te vinden', categorieId: 'x'));
    final stappen = <int>[];
    expect(await s.zoekFotosVoorAlle(voortgang: (k, _) => stappen.add(k)), 1);
    expect(stappen, [1, 2]);
  });
}
