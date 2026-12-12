import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:receptenapp/app_state.dart';
import 'package:receptenapp/data/models.dart';
import 'package:receptenapp/data/seed.dart';
import 'package:receptenapp/theme.dart';
import 'package:receptenapp/ui/categorie_svg.dart';
import 'package:sembast/sembast_memory.dart';

Future<AppState> nieuweState([String naam = 'test.db']) async {
  final db = await newDatabaseFactoryMemory().openDatabase(naam);
  return AppState(db);
}

void main() {
  group('Recept', () {
    test('totale tijd is snijden + koken + bakken', () {
      final r = Recipe(naam: 'x', categorieId: 'c', tijdSnijden: 5, tijdKoken: 10, tijdBakken: 20);
      expect(r.totaleTijd, 35);
    });

    test('blijft gelijk na opslaan en teruglezen (JSON)', () {
      final origineel = voorbeeldRecepten().first;
      final terug = Recipe.fromJson(origineel.id, origineel.toJson());
      expect(terug.naam, origineel.naam);
      expect(terug.subcategorieId, 'hoofdgerecht-pasta');
      expect(terug.ingredienten.length, origineel.ingredienten.length);
      expect(terug.ingredienten[4].hoeveelheid, 450);
      expect(terug.ingredienten.last.hoeveelheid, isNull);
      expect(terug.stappen, origineel.stappen);
      expect(terug.lekkerErbij, origineel.lekkerErbij);
      expect(terug.voeding['energie'], 459);
    });
  });

  group('Database', () {
    test('standaardcategorieën: Slowcooker naast Hoofdgerecht, met subcategorieën', () async {
      final s = await nieuweState();
      await s.laad();
      final hoofd = s.hoofdcategorieen.map((c) => c.naam).toList();
      expect(hoofd.take(2), ['Hoofdgerecht', 'Slowcooker']);
      expect(
        s.subcategorieenVan('hoofdgerecht').map((c) => c.naam),
        containsAll(['Pasta', 'Rijstgerecht', 'Aardappelgerecht', 'Ovengerecht', 'Risotto', 'Stoof']),
      );
    });

    test('categorieën worden niet dubbel aangemaakt bij een tweede start', () async {
      final factory = newDatabaseFactoryMemory();
      final db = await factory.openDatabase('x.db');
      await AppState(db).laad();
      final tweede = AppState(db);
      await tweede.laad();
      expect(tweede.categorieen.length, standaardCategorieen.length);
    });

    test('recept blijft bewaard na herstart', () async {
      final factory = newDatabaseFactoryMemory();
      var db = await factory.openDatabase('r.db');
      final s = AppState(db);
      await s.laad();
      expect(await s.voegVoorbeeldenToe(), 3);
      expect(await s.voegVoorbeeldenToe(), 0, reason: 'geen dubbele voorbeelden');
      await db.close();

      db = await factory.openDatabase('r.db');
      final na = AppState(db);
      await na.laad();
      expect(na.recepten.map((r) => r.naam), containsAll(['Pasta puttanesca', 'Pulled pork', 'Pannenkoeken']));
      expect(na.receptenIn('slowcooker').single.naam, 'Pulled pork');
    });

    test('accentkleur blijft bewaard', () async {
      final factory = newDatabaseFactoryMemory();
      final db = await factory.openDatabase('a.db');
      final s = AppState(db);
      await s.laad();
      expect(s.accentIndex, 0, reason: 'standaard Teal');
      await s.kiesAccent(4);
      final na = AppState(db);
      await na.laad();
      expect(accentKleuren[na.accentIndex].naam, 'Terracotta');
    });

    test('verwijderen', () async {
      final s = await nieuweState();
      await s.laad();
      await s.voegVoorbeeldenToe();
      final id = s.recepten.first.id;
      await s.verwijder(id);
      expect(s.recepten.any((r) => r.id == id), isFalse);
    });
  });

  group('Zoeken', () {
    late AppState s;
    setUp(() async {
      s = await nieuweState();
      await s.laad();
      await s.voegVoorbeeldenToe();
    });

    test('op naam', () => expect(s.zoek('puttan').single.naam, 'Pasta puttanesca'));
    test(
      'op ingrediënt',
      () => expect(s.zoek('knoflook').map((r) => r.naam), containsAll(['Pasta puttanesca', 'Pulled pork'])),
    );
    test('op soort gerecht', () => expect(s.zoek('pasta').single.naam, 'Pasta puttanesca'));
    test('op categorie', () => expect(s.zoek('slowcooker').single.naam, 'Pulled pork'));
    test('leeg zoekwoord geeft niets', () => expect(s.zoek('  '), isEmpty));
  });

  test('er zijn precies 8 accentkleuren, Teal eerst', () {
    expect(accentKleuren.length, 8);
    expect(accentKleuren.first.naam, 'Teal');
  });

  test('tijdtekst', () {
    expect(tijdTekst(15), '15 min');
    expect(tijdTekst(90), '1 uur 30 min');
    expect(tijdTekst(480), '8 uur');
  });

  test('elke hoofdcategorie en Alle heeft een eigen plaatje', () {
    for (final c in standaardCategorieen.where((c) => c.isHoofdcategorie)) {
      expect(categorieSvg.containsKey(c.id), isTrue, reason: c.id);
    }
    expect(categorieSvg.containsKey('alle'), isTrue);
    expect(categorieSvg.containsKey('standaard'), isTrue, reason: 'gekruist bestek voor nieuwe categorieën');
  });

  test('foto bewaren, teruglezen en weghalen bij verwijderen', () async {
    final db = await newDatabaseFactoryMemory().openDatabase('foto.db');
    final s = AppState(db);
    await s.laad();
    await s.voegVoorbeeldenToe();
    final id = s.recepten.first.id;
    await s.zetFoto(id, Uint8List.fromList([1, 2, 3]));
    final opnieuw = AppState(db);
    await opnieuw.laad();
    expect(opnieuw.foto(id), [1, 2, 3]);
    await opnieuw.verwijder(id);
    final derde = AppState(db);
    await derde.laad();
    expect(derde.foto(id), isNull);
  });
}
