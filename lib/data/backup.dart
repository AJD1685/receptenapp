/// Back-up maken en terugzetten: alle recepten, categorieën, foto's en
/// instellingen in één JSON-bestand.
library;

import 'dart:convert';

import 'package:sembast/sembast.dart';

import 'repositories.dart';

const backupFormaat = 'recepten-backup';
const backupVersie = 1;

/// Wat er in een back-upbestand zit, voor de bevestigingsvraag.
class BackupInhoud {
  BackupInhoud(this.data);
  final Map<String, Object?> data;

  Map<String, Object?> _store(String naam) => (data[naam] as Map?)?.cast<String, Object?>() ?? <String, Object?>{};

  int get aantalRecepten => _store('recepten').length;
  int get aantalCategorieen => _store('categorieen').length;
  int get aantalFotos => _store('fotos').length;
  DateTime? get gemaakt => DateTime.tryParse(data['gemaakt'] as String? ?? '');
}

class OngeldigeBackup implements Exception {
  OngeldigeBackup(this.reden);
  final String reden;
  @override
  String toString() => reden;
}

/// Maakt de back-up als JSON-tekst.
Future<String> maakBackup(Database db, {DateTime? moment}) async {
  final data = <String, Object?>{
    'formaat': backupFormaat,
    'versie': backupVersie,
    'gemaakt': (moment ?? DateTime.now()).toIso8601String(),
  };
  for (final e in backupStores.entries) {
    final records = await e.value.find(db);
    data[e.key] = {for (final r in records) r.key: r.value};
  }
  return jsonEncode(data);
}

/// Leest en controleert een back-upbestand.
BackupInhoud leesBackup(String tekst) {
  Object? json;
  try {
    json = jsonDecode(tekst);
  } on FormatException {
    throw OngeldigeBackup('Dit bestand is geen back-up van Recepten.');
  }
  if (json is! Map || json['formaat'] != backupFormaat) {
    throw OngeldigeBackup('Dit bestand is geen back-up van Recepten.');
  }
  final versie = json['versie'];
  if (versie is! int || versie > backupVersie) {
    throw OngeldigeBackup('Deze back-up komt uit een nieuwere versie van de app. Werk de app eerst bij.');
  }
  return BackupInhoud(json.cast<String, Object?>());
}

/// Zet een back-up terug.
/// [vervangen]: eerst alles wissen. Anders samenvoegen: recepten en categorieën uit de
/// back-up komen erbij (of overschrijven die met dezelfde id); je instellingen blijven.
Future<void> zetBackupTerug(Database db, BackupInhoud inhoud, {required bool vervangen}) async {
  await db.transaction((txn) async {
    for (final e in backupStores.entries) {
      if (!vervangen && e.key == 'instellingen') continue;
      if (vervangen) await e.value.delete(txn);
      final records = (inhoud.data[e.key] as Map?) ?? const {};
      for (final r in records.entries) {
        await e.value.record('${r.key}').put(txn, r.value);
      }
    }
  });
}

/// Bestandsnaam zoals "recepten-backup-2026-12-12.json".
String backupBestandsnaam(DateTime d) =>
    'recepten-backup-${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}.json';
