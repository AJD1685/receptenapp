import 'package:flutter_test/flutter_test.dart';
import 'package:receptenapp/app_state.dart';
import 'package:receptenapp/data/backup.dart';
import 'package:receptenapp/data/backup_map.dart';
import 'package:receptenapp/ui/datum.dart';
import 'package:sembast/sembast_memory.dart';

var _teller = 0;

Future<(AppState, Database)> _nieuw() async {
  final db = await newDatabaseFactoryMemory().openDatabase('f35-${_teller++}.db');
  final s = AppState(db);
  await s.laad();
  await s.voegVoorbeeldenToe();
  return (s, db);
}

void main() {
  test('Snacks heet nu Hapjes, ook in een bestaande app, maar maar Ã©Ã©n keer', () async {
    final db = await newDatabaseFactoryMemory().openDatabase('hapjes.db');
    await stringMapStoreFactory.store('categorieen').record('snacks').put(db, {
      'naam': 'Snacks',
      'parentId': null,
      'volgorde': 7,
    });
    final s = AppState(db);
    await s.laad();
    expect(s.categorie('snacks')?.naam, 'Hapjes');
    await s.hernoemCategorie('snacks', 'Snacks');
    await s.laad();
    expect(s.categorie('snacks')?.naam, 'Snacks', reason: 'een eigen keuze daarna blijft staan');
  });

  test('planner: toevoegen, dubbel negeren, weghalen, onthouden', () async {
    final (s, _) = await _nieuw();
    final r = s.recepten.first;
    final dag = DateTime(2026, 12, 14);
    await s.zetInPlanner(dag, r.id);
    await s.zetInPlanner(dag, r.id);
    expect(s.geplandOp(dag).map((x) => x.id), [r.id]);
    await s.laad();
    expect(s.geplandOp(dag), hasLength(1));
    await s.haalUitPlanner(dag, r.id);
    expect(s.geplandOp(dag), isEmpty);
    expect(s.planning, isEmpty);
  });

  test('verwijderd recept verdwijnt uit de planner', () async {
    final (s, _) = await _nieuw();
    final r = s.recepten.first;
    await s.zetInPlanner(DateTime(2026, 12, 14), r.id);
    await s.verwijder(r.id);
    expect(s.planning, isEmpty);
  });

  test('planner zit in de back-up', () async {
    final (s, db) = await _nieuw();
    await s.zetInPlanner(DateTime(2026, 12, 14), s.recepten.first.id);
    final tekst = await maakBackup(db);
    final (doel, _) = await _nieuw();
    await doel.zetTerug(leesBackup(tekst), vervangen: true);
    expect(doel.geplandOp(DateTime(2026, 12, 14)), hasLength(1));
  });

  test('alleen de 2 nieuwste back-ups blijven; andere bestanden blijven met rust', () {
    expect(
      oudeBackups([
        'recepten-backup-2026-10-01.json',
        'boodschappen.txt',
        'recepten-backup-2026-12-01.json',
        'recepten-backup-2026-11-01.json',
        'recepten-backup.json',
      ]),
      ['recepten-backup-2026-10-01.json'],
    );
    expect(oudeBackups(['recepten-backup-2026-12-01.json'], bewaar: 1), isEmpty);
  });

  test('back-up nodig na een maand', () {
    final nu = DateTime(2026, 12, 12);
    expect(backupNodig(null, nu), isTrue);
    expect(backupNodig(DateTime(2026, 11, 20), nu), isFalse);
    expect(backupNodig(DateTime(2026, 11, 12), nu), isTrue);
  });

  test('herinnering: niet bij een nieuwe app, wel na een maand zonder back-up', () async {
    final (s, _) = await _nieuw();
    expect(s.backupHerinnering, isFalse, reason: 'net begonnen');
    s.laatsteBackup = DateTime.now().subtract(const Duration(days: 40));
    expect(s.backupHerinnering, isTrue);
    await s.herinnerLater();
    expect(s.backupHerinnering, isFalse);
  });

  test('daglabels', () {
    final za = DateTime(2026, 12, 12);
    expect(dagLabel(za, za), ('Vandaag', 'zaterdag 12 december'));
    expect(dagLabel(DateTime(2026, 12, 13), za), ('Morgen', 'zondag 13 december'));
    expect(dagLabel(DateTime(2026, 12, 14), za), ('Maandag', '14 december'));
  });
}
