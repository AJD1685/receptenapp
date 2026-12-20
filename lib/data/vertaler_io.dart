import 'dart:io';

import 'package:google_mlkit_translation/google_mlkit_translation.dart';

/// Vertalen met ML Kit van Google. Het Nederlandse taalpakket (ongeveer 30 MB) wordt
/// één keer opgehaald; daarna werkt het zonder internet.
Future<bool> kanVertalen() async => Platform.isAndroid || Platform.isIOS;

Future<List<String>> vertaalNaarNederlands(List<String> zinnen, {void Function(String)? voortgang}) async {
  final pakketten = OnDeviceTranslatorModelManager();
  for (final taal in [TranslateLanguage.english, TranslateLanguage.dutch]) {
    if (await pakketten.isModelDownloaded(taal.bcpCode)) continue;
    voortgang?.call('Nederlands taalpakket ophalen (eenmalig, ongeveer 30 MB)…');
    final gelukt = await pakketten
        .downloadModel(taal.bcpCode, isWifiRequired: false)
        .timeout(const Duration(minutes: 5));
    if (!gelukt) throw StateError('Taalpakket ophalen is niet gelukt.');
  }
  voortgang?.call('Vertalen naar het Nederlands…');
  final vertaler = OnDeviceTranslator(
    sourceLanguage: TranslateLanguage.english,
    targetLanguage: TranslateLanguage.dutch,
  );
  try {
    return [for (final z in zinnen) await vertaler.translateText(z)];
  } finally {
    await vertaler.close();
  }
}
