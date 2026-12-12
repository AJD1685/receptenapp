/// De back-upmap op Android: één keer gekozen, daarna schrijft de app er zelf in.
library;

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

const _kanaal = MethodChannel('recepten/backupmap');

/// Alleen de Android-app kan zelf back-ups in een map zetten.
bool get automatischeBackupMogelijk => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

class BackupMap {
  const BackupMap._();

  /// Laat de gebruiker een map kiezen; geeft de map terug, of null bij annuleren.
  static Future<String?> kies() => _kanaal.invokeMethod<String>('kies');

  static Future<bool> heeftToegang(String map) async =>
      await _kanaal.invokeMethod<bool>('toegang', {'map': map}) ?? false;

  static Future<String?> naam(String map) => _kanaal.invokeMethod<String>('naam', {'map': map});

  static Future<List<String>> bestanden(String map) async =>
      (await _kanaal.invokeListMethod<String>('bestanden', {'map': map})) ?? [];

  static Future<void> schrijf(String map, String naam, Uint8List bytes) =>
      _kanaal.invokeMethod('schrijf', {'map': map, 'naam': naam, 'bytes': bytes});

  static Future<void> verwijder(String map, String naam) =>
      _kanaal.invokeMethod('verwijder', {'map': map, 'naam': naam});

  static Future<void> loslaten(String map) => _kanaal.invokeMethod('loslaten', {'map': map});
}

final _backupNaam = RegExp(r'^recepten-backup-\d{4}-\d{2}-\d{2}\.json$');

/// De back-ups die weg mogen: alles behalve de [bewaar] nieuwste.
/// Andere bestanden in de map worden nooit aangeraakt.
List<String> oudeBackups(Iterable<String> namen, {int bewaar = 2}) {
  final backups = namen.where(_backupNaam.hasMatch).toList()..sort((a, b) => b.compareTo(a));
  return backups.skip(bewaar).toList();
}

/// Is het tijd voor een nieuwe back-up (na een maand)?
bool backupNodig(DateTime? laatste, DateTime nu) => laatste == null || nu.difference(laatste).inDays >= 30;
