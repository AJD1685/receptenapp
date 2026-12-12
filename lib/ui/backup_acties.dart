import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../data/backup.dart';
import '../data/backup_map.dart';
import '../theme.dart';
import 'recipe_detail_screen.dart' show datumTekst;

void _melding(BuildContext context, String tekst) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(tekst)));

/// Maakt een back-upbestand en laat de gebruiker kiezen waar het komt.
Future<void> maakBackupBestand(BuildContext context, AppState state) async {
  try {
    final tekst = await state.maakBackupTekst();
    final nu = DateTime.now();
    var naam = backupBestandsnaam(nu);
    final bytes = Uint8List.fromList(utf8.encode(tekst));
    final mobieleWebapp =
        kIsWeb && (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.android);
    if (mobieleWebapp) {
      // Steeds dezelfde naam: dan vraagt iOS bij opslaan of de vorige vervangen mag worden.
      naam = 'recepten-backup.json';
      // Webapp op iPhone/iPad (of Android-browser): het deelmenu, met o.a. "Bewaar in Bestanden".
      // Kan de browser geen bestanden delen, dan wordt het gewoon gedownload.
      final r = await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'application/json', name: naam)],
          fileNameOverrides: [naam],
          title: 'Back-up van Recepten',
          downloadFallbackEnabled: true,
        ),
      );
      if (r.status == ShareResultStatus.dismissed) return;
    } else {
      final plek = await FilePicker.saveFile(
        fileName: naam,
        bytes: bytes,
        mimeType: 'application/json',
        dialogTitle: 'Back-up opslaan',
      );
      // In de webapp op de computer wordt het bestand gedownload; daar komt geen plek terug.
      if (plek == null && !kIsWeb) return;
    }
    await state.backupGemaakt();
    if (context.mounted) {
      _melding(context, 'Back-up opgeslagen: ${state.recepten.length} recepten.');
    }
  } catch (e) {
    if (context.mounted) _melding(context, 'De back-up kon niet worden opgeslagen.');
  }
}

/// Laat een back-upbestand kiezen, toont wat erin zit en zet het terug.
Future<void> zetBackupBestandTerug(BuildContext context, AppState state) async {
  final BackupInhoud inhoud;
  try {
    final bestanden = await FilePicker.pickFiles(dialogTitle: 'Kies een back-up');
    if (bestanden.isEmpty) return;
    final bytes = await bestanden.first.xFile.readAsBytes();
    inhoud = leesBackup(utf8.decode(bytes, allowMalformed: true));
  } on OngeldigeBackup catch (e) {
    if (context.mounted) _melding(context, e.reden);
    return;
  } catch (_) {
    if (context.mounted) _melding(context, 'Het bestand kon niet worden gelezen.');
    return;
  }
  if (!context.mounted) return;

  final gemaakt = inhoud.gemaakt;
  final keuze = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Back-up terugzetten'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (gemaakt != null) Text('Gemaakt op ${datumTekst(gemaakt)}.'),
          Text(
            'Bevat ${inhoud.aantalRecepten} recepten, ${inhoud.aantalCategorieen} (sub)categorieën '
            'en ${inhoud.aantalFotos} foto\'s.',
          ),
          const SizedBox(height: 12),
          const Text(
            'Samenvoegen: de recepten uit de back-up komen erbij. Een recept dat al bestaat '
            'wordt vervangen door de versie uit de back-up.',
            style: TextStyle(fontSize: 13.5, color: gedempt),
          ),
          const SizedBox(height: 8),
          Text(
            'Alles vervangen: je huidige ${state.recepten.length} recepten en instellingen worden '
            'gewist en vervangen door de back-up.',
            style: const TextStyle(fontSize: 13.5, color: gedempt),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuleren')),
        TextButton(
          onPressed: () => Navigator.pop(ctx, 'vervangen'),
          style: TextButton.styleFrom(foregroundColor: const Color(0xFFB42318)),
          child: const Text('Alles vervangen'),
        ),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'samenvoegen'), child: const Text('Samenvoegen')),
      ],
    ),
  );
  if (keuze == null) return;
  try {
    await state.zetTerug(inhoud, vervangen: keuze == 'vervangen');
    if (context.mounted) {
      _melding(context, 'Back-up teruggezet. Je hebt nu ${state.recepten.length} recepten.');
    }
  } catch (_) {
    if (context.mounted) _melding(context, 'Terugzetten is niet gelukt; er is niets veranderd.');
  }
}

/// Android: map kiezen voor de maandelijkse back-up en meteen de eerste maken.
Future<void> kiesBackupMap(BuildContext context, AppState state) async {
  try {
    final map = await BackupMap.kies();
    if (map == null) return;
    final oud = state.backupMap;
    await state.zetBackupMap(map, await BackupMap.naam(map));
    if (oud != null && oud != map) await BackupMap.loslaten(oud);
    await state.automatischeBackup(altijd: true);
    if (context.mounted) {
      _melding(context, 'Gelukt: elke maand komt er een back-up in ${state.backupMapNaam ?? 'deze map'}.');
    }
  } catch (_) {
    if (context.mounted) _melding(context, 'In deze map kan de app niet schrijven. Kies een andere map.');
  }
}

Future<void> stopAutomatischeBackup(BuildContext context, AppState state) async {
  final map = state.backupMap;
  await state.zetBackupMap(null, null);
  if (map != null) await BackupMap.loslaten(map).catchError((_) {});
}
