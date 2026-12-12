import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:receptenapp/app_state.dart';
import 'package:receptenapp/data/backup.dart';
import 'package:sembast/sembast_memory.dart';

var _teller = 0;

Future<AppState> _nieuw({bool voorbeelden = true}) async {
  final s = AppState(await newDatabaseFactoryMemory().openDatabase('f3-${_teller++}.db'));
  await s.laad();
  if (voorbeelden) await s.voegVoorbeeldenToe();
  return s;
}

void main() {
  group('categorieën beheren', () {
    test('toevoegen, hernoemen en onthouden', () async {
      final s = await _nieuw();
      final c = await s.voegCategorieToe('  Bakken ');
      expect(c.naam, 'Bakken');
      expect(s.hoofdcategorieen.last.id, c.id, reason: 'nieuwe categorie komt achteraan');
      final sub = await s.voegCategorieToe('Taart', parentId: c.id);
      expect(s.subcategorieenVan(c.id).single.id, sub.id);
      await s.hernoemCategorie(c.id, 'Bakken & taart');
      await s.laad();
      expect(s.categorie(c.id)?.naam, 'Bakken & taart');
      expect(s.categorie(sub.id)?.parentId, c.id);
    });

    test('volgorde veranderen blijft bewaard', () async {
      final s = await _nieuw();
      final ids = [for (final c in s.hoofdcategorieen) c.id];
      final omgekeerd = ids.reversed.toList();
      await s.herschikCategorieen(omgekeerd);
      await s.laad();
      expect([for (final c in s.hoofdcategorieen) c.id], omgekeerd);
    });

    test('hoofdcategorie verwijderen verplaatst de recepten', () async {
      final s = await _nieuw();
      expect(s.receptenIn('slowcooker'), hasLength(1));
      await s.verwijderCategorie('slowcooker', verplaatsNaar: 'hoofdgerecht');
      expect(s.categorie('slowcooker'), isNull);
      final pork = s.recepten.firstWhere((r) => r.naam == 'Pulled pork');
      expect(pork.categorieId, 'hoofdgerecht');
      expect(s.recepten, hasLength(3), reason: 'recepten worden nooit verwijderd');
    });

    test('hoofdcategorie met subs verwijderen haalt de subs ook weg', () async {
      final s = await _nieuw();
      await s.verwijderCategorie('hoofdgerecht', verplaatsNaar: 'lunch');
      expect(s.subcategorieenVan('hoofdgerecht'), isEmpty);
      expect(s.categorie('hoofdgerecht-pasta'), isNull);
      final pasta = s.recepten.firstWhere((r) => r.naam == 'Pasta puttanesca');
      expect([pasta.categorieId, pasta.subcategorieId], ['lunch', null]);
    });

    test('subcategorie verwijderen: recept blijft in de hoofdcategorie', () async {
      final s = await _nieuw();
      await s.verwijderCategorie('hoofdgerecht-pasta');
      final pasta = s.recepten.firstWhere((r) => r.naam == 'Pasta puttanesca');
      expect([pasta.categorieId, pasta.subcategorieId], ['hoofdgerecht', null]);
    });
  });

  group('back-up', () {
    test('alles vervangen zet recepten, foto\'s, categorieën en instellingen terug', () async {
      final bron = await _nieuw();
      await bron.kiesAccent(3);
      await bron.voegCategorieToe('Bakken');
      final id = bron.recepten.first.id;
      await bron.zetFoto(id, Uint8List.fromList([9, 8, 7]));
      final tekst = await bron.maakBackupTekst();

      final doel = await _nieuw(voorbeelden: false);
      final inhoud = leesBackup(tekst);
      expect(inhoud.aantalRecepten, 3);
      expect(inhoud.aantalFotos, 1);
      await doel.zetTerug(inhoud, vervangen: true);
      expect(doel.recepten.map((r) => r.naam), bron.recepten.map((r) => r.naam));
      expect(doel.foto(id), [9, 8, 7]);
      expect(doel.hoofdcategorieen.any((c) => c.naam == 'Bakken'), isTrue);
      expect(doel.accentIndex, 3);
    });

    test('samenvoegen houdt bestaande recepten en instellingen', () async {
      final bron = await _nieuw();
      final tekst = await bron.maakBackupTekst();
      final doel = await _nieuw(voorbeelden: false);
      await doel.kiesAccent(5);
      await doel.voegCategorieToe('Eigen');
      final ander = bron.recepten.first.verplaatst('lunch', null);
      // Een eigen recept dat niet in de back-up staat
      await doel.bewaar(ander.copyWith(favoriet: true));
      final eigen = doel.recepten.single;
      await doel.verwijder(eigen.id);
      await doel.voegVoorbeeldenToe(); // 3 eigen recepten met andere id's
      await doel.zetTerug(leesBackup(tekst), vervangen: false);
      expect(doel.recepten, hasLength(6));
      expect(doel.accentIndex, 5, reason: 'instellingen blijven bij samenvoegen');
      expect(doel.hoofdcategorieen.any((c) => c.naam == 'Eigen'), isTrue);
    });

    test('verkeerd bestand wordt geweigerd', () {
      expect(() => leesBackup('geen json'), throwsA(isA<OngeldigeBackup>()));
      expect(() => leesBackup('{"iets": 1}'), throwsA(isA<OngeldigeBackup>()));
      expect(
        () => leesBackup('{"formaat": "recepten-backup", "versie": 99}'),
        throwsA(isA<OngeldigeBackup>().having((e) => e.reden, 'reden', contains('nieuwere versie'))),
      );
    });

    test('bestandsnaam met datum', () {
      expect(backupBestandsnaam(DateTime(2026, 3, 7)), 'recepten-backup-2026-03-07.json');
    });

    test('laatste back-up wordt onthouden', () async {
      final s = await _nieuw(voorbeelden: false);
      expect(s.laatsteBackup, isNull);
      await s.backupGemaakt();
      await s.laad();
      expect(s.laatsteBackup, isNotNull);
    });
  });
}
