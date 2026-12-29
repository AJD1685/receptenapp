import 'dart:async';

import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/engels.dart';
import '../data/importeren.dart';
import '../data/importeur.dart';
import '../data/models.dart';
import '../data/tekstherkenning.dart';
import '../data/vertaler.dart';
import 'onzichtbare_browser.dart';
import 'recipe_edit_screen.dart';
import 'scherm.dart';

enum ImportSoort { link, tekst, foto, pdf }

/// De categorie waarin een import terechtkomt (het plusje binnen een categorie).
class ImportDoel {
  const ImportDoel(this.categorieId, [this.subcategorieId]);
  final String categorieId;
  final String? subcategorieId;
}

Importeur _importeur(BuildContext context) =>
    Importeur(context.read<AppState>().sync, paginaViaBrowser: kIsWeb ? null : paginaViaOnzichtbareBrowser);

/// Begint een import vanuit het plusmenu.
Future<void> startImport(BuildContext context, ImportSoort soort, {ImportDoel? doel}) async {
  switch (soort) {
    case ImportSoort.link:
      final link = await _vraagLink(context);
      if (link != null && context.mounted) await importeerLink(context, link, doel: doel);
    case ImportSoort.tekst:
      await Navigator.of(context).push(scherm('Recept uit tekst', _TekstScherm(doel: doel)));
    case ImportSoort.foto:
      if (!kanFotosLezen && context.read<AppState>().sync.sleutel == null) {
        return _melding(context, '$inloggenVoorFotos Tekst plakken kan altijd.');
      }
      // In de webapp laat de browser zelf kiezen (op een telefoon ook: foto maken).
      final bron = kIsWeb ? ImageSource.gallery : await _kiesFotoBron(context);
      if (bron == null || !context.mounted) return;
      final foto = await ImagePicker().pickImage(source: bron, maxWidth: 2400, maxHeight: 2400);
      if (foto == null || !context.mounted) return;
      await importeerFoto(context, foto.path, lees: foto.readAsBytes, naam: foto.name, doel: doel);
    case ImportSoort.pdf:
      if (!kanFotosLezen && context.read<AppState>().sync.sleutel == null) {
        return _melding(context, '$inloggenVoorFotos Tekst plakken kan altijd.');
      }
      final keuze = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        dialogTitle: 'Kies een PDF',
      );
      final bestand = keuze.firstOrNull;
      if (bestand == null || !context.mounted) return;
      await importeerPdf(context, bestand.path ?? '', lees: bestand.readAsBytes, naam: bestand.name, doel: doel);
  }
}

Future<void> importeerLink(BuildContext context, String link, {ImportDoel? doel}) =>
    _metVoortgang(context, (voortgang) => _importeur(context).vanLink(link, voortgang: voortgang), doel: doel);

Future<void> importeerTekst(
  BuildContext context,
  String tekst, {
  bool vervang = false,
  String bron = '',
  ImportDoel? doel,
}) => _metVoortgang(
  context,
  (_) async => _importeur(context).vanTekst(tekst, bron: bron),
  vervang: vervang,
  doel: doel,
);

Future<void> importeerFoto(
  BuildContext context,
  String pad, {
  Future<Uint8List> Function()? lees,
  String? naam,
  ImportDoel? doel,
}) => _metVoortgang(context, (voortgang) {
  voortgang('Tekst op de foto lezen…');
  return _importeur(context).vanFoto(pad, lees: lees, naam: naam ?? 'foto.jpg');
}, doel: doel);

Future<void> importeerPdf(
  BuildContext context,
  String pad, {
  Future<Uint8List> Function()? lees,
  String? naam,
  ImportDoel? doel,
}) => _metVoortgang(
  context,
  (voortgang) => _importeur(context).vanPdf(pad, voortgang: voortgang, lees: lees, naam: naam ?? 'recept.pdf'),
  doel: doel,
);

/// Iets dat vanuit een andere app is gedeeld: een link, tekst, foto of PDF.
Future<void> importeerGedeeld(BuildContext context, Map<String, String?> gedeeld) async {
  final pad = gedeeld['pad'];
  switch (gedeeld['soort']) {
    case 'foto' when pad != null:
      return importeerFoto(context, pad);
    case 'pdf' when pad != null:
      return importeerPdf(context, pad);
    default:
      final tekst = (gedeeld['tekst'] ?? '').trim();
      if (tekst.isEmpty) return;
      // Een korte tekst met een link is een gedeelde pagina of post; anders een recept als tekst.
      final link = eersteLink(tekst);
      if (link != null && tekst.length < 400) return importeerLink(context, tekst);
      return importeerTekst(context, tekst);
  }
}

// ---------------------------------------------------------------------------

void _melding(BuildContext context, String tekst) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(tekst)));

/// Voert [werk] uit met een voortgangsvenster en opent daarna het recept om te controleren.
/// Met [vervang] komt dat scherm in de plaats van het huidige (het tekstscherm).
Future<void> _metVoortgang(
  BuildContext context,
  Future<ImportResultaat> Function(void Function(String)) werk, {
  bool vervang = false,
  ImportDoel? doel,
}) async {
  final tekst = ValueNotifier('Bezig…');
  final importeur = _importeur(context);
  final nav = Navigator.of(context);
  // Het voortgangsvenster staat boven alles (in de hoofdnavigator), niet in het tabblad.
  final venster = Navigator.of(context, rootNavigator: true);
  var open = true;
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PopScope(
        canPop: false,
        child: AlertDialog(
          content: Row(
            children: [
              const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
              const SizedBox(width: 20),
              Expanded(
                child: ValueListenableBuilder(valueListenable: tekst, builder: (_, t, _) => Text(t)),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() => open = false),
  );
  ImportResultaat? resultaat;
  String? fout;
  String? geweigerd;
  try {
    resultaat = await _inNederlands(await werk((t) => tekst.value = t), (t) => tekst.value = t, importeur);
  } on SiteWeigert catch (e) {
    geweigerd = e.link;
  } on ImportFout catch (e) {
    fout = e.melding;
  } catch (e) {
    fout = 'Importeren is niet gelukt. Probeer het nog eens, of plak de tekst van het recept.';
  }
  if (open) venster.pop();
  tekst.dispose();
  if (!context.mounted) return;
  if (geweigerd != null) {
    final plakken = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Deze website laat de app niet binnen'),
        content: const Text(
          'Deze site houdt verzoeken van apps tegen, dus de app kan het recept niet zelf ophalen.\n\n'
          'Open het recept in je browser, kopieer de ingrediënten en de bereiding, en plak ze hier. '
          'Een Engels recept wordt dan ook vertaald.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Annuleren')),
          FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Tekst plakken')),
        ],
      ),
    );
    if (plakken == true) await nav.push(scherm('Recept uit tekst', _TekstScherm(bron: geweigerd, doel: doel)));
    return;
  }
  if (fout != null) {
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Niet gelukt'),
        content: Text(fout!),
        actions: [TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('OK'))],
      ),
    );
    return;
  }
  final state = context.read<AppState>();
  final recept = _alsRecept(resultaat!.concept, state, doel);
  if (resultaat.melding != null) _melding(context, resultaat.melding!);
  final route = scherm<void>('Recept controleren', RecipeEditScreen(voorstel: recept, voorstelFoto: resultaat.foto));
  await (vervang ? nav.pushReplacement(route) : nav.push(route));
}

/// Vertaalt een Engels recept. Lukt dat niet, dan blijft het Engels staan, met een melding.
Future<ImportResultaat> _inNederlands(ImportResultaat r, void Function(String) voortgang, Importeur importeur) async {
  if (!isEngels(r.concept)) return r;
  ImportResultaat met(String melding) =>
      ImportResultaat(r.concept, foto: r.foto, melding: [?r.melding, melding].join(' '));
  // In de webapp vertaalt de eigen server (DeepL), zodat het in elke browser werkt.
  // Lukt dat niet, dan de vertaler van Chrome (als die er is).
  String? serverFout;
  if (kIsWeb && importeur.sync.sleutel != null) {
    voortgang('Vertalen naar het Nederlands…');
    try {
      await vertaalConcept(r.concept, importeur.vertaalViaServer);
      return met('Vertaald uit het Engels met DeepL. Loop het even na.');
    } on ImportFout catch (e) {
      serverFout = e.melding;
    } catch (_) {
      serverFout = 'Vertalen via de server is niet gelukt.';
    }
  }
  if (!await kanVertalen()) {
    if (serverFout != null) return met('Dit recept is nog Engels. $serverFout');
    return met(
      kIsWeb
          ? 'Dit recept is Engels. Vertalen kan als je bent ingelogd bij Synchroniseren.'
          : 'Dit recept is Engels. Vertalen is op dit toestel niet beschikbaar.',
    );
  }
  try {
    await vertaalConcept(r.concept, (zinnen) => vertaalNaarNederlands(zinnen, voortgang: voortgang));
    return met('Vertaald uit het Engels met Google Translate. Loop het even na.');
  } catch (_) {
    return met('Vertalen is niet gelukt; het recept is nog Engels. Heb je internet?');
  }
}

/// Maakt een recept van het concept, in de categorie van [doel] of anders een gegokte.
Recipe _alsRecept(Concept c, AppState state, ImportDoel? doel) {
  var (categorie, sub) = raadCategorie(c, state.categorieen);
  if (doel != null) {
    // De gegokte subcategorie blijft alleen staan als die bij deze categorie hoort.
    sub = doel.subcategorieId ?? (categorie == doel.categorieId ? sub : null);
    categorie = doel.categorieId;
  }
  return Recipe(
    naam: c.naam,
    categorieId: categorie,
    subcategorieId: sub,
    personen: c.personen ?? 4,
    tijdSnijden: c.tijdSnijden,
    tijdKoken: c.tijdKoken,
    tijdBakken: c.tijdBakken,
    ingredienten: c.ingredienten,
    stappen: c.stappen,
    bron: c.bron,
  );
}

/// Gokt de categorie aan de hand van woorden in de naam, stappen en ingrediënten.
/// De gebruiker ziet het resultaat en kan het nog aanpassen.
(String, String?) raadCategorie(Concept c, List<Category> categorieen) {
  final naam = c.naam.toLowerCase();
  final alles = [naam, ...c.stappen, for (final i in c.ingredienten) i.naam].join(' ').toLowerCase();
  final ids = {for (final k in categorieen) k.id};
  String? kies(String id) => ids.contains(id) ? id : null;
  bool heeft(String tekst, List<String> woorden) => woorden.any(tekst.contains);

  String? hoofd;
  String? sub;
  if (heeft(alles, ['slowcooker', 'slow cooker'])) {
    hoofd = kies('slowcooker');
  } else if (heeft(naam, ['soep', 'bouillon'])) {
    hoofd = kies('soepen');
  } else if (heeft(naam, ['salade'])) {
    hoofd = kies('salades');
  } else if (heeft(naam, [
    'taart',
    'cake',
    'toetje',
    'dessert',
    'tiramisu',
    'mousse',
    'ijs ',
    'pudding',
    'brownie',
    'koek',
  ])) {
    hoofd = kies('nagerecht');
  } else if (heeft(naam, ['ontbijt', 'pannenkoek', 'granola', 'smoothie', 'overnight oats', 'omelet', 'wentelteef'])) {
    hoofd = kies('ontbijt');
  } else if (heeft(naam, ['tosti', 'wrap', 'sandwich', 'broodje', 'lunch'])) {
    hoofd = kies('lunch');
  } else if (heeft(naam, ['hapje', 'borrel', 'dip', 'bitterbal', 'nacho', 'snack', 'carpaccio'])) {
    hoofd = kies('snacks');
  }
  if (hoofd == null) {
    hoofd = kies('hoofdgerecht');
    if (hoofd != null) {
      if (heeft(naam, ['risotto'])) {
        sub = kies('hoofdgerecht-risotto');
      } else if (heeft(naam, [
        'pasta',
        'spaghetti',
        'lasagne',
        'penne',
        'macaroni',
        'tagliatelle',
        'gnocchi',
        'carbonara',
      ])) {
        sub = kies('hoofdgerecht-pasta');
      } else if (heeft(naam, ['rijst', 'nasi', 'curry', 'paella', 'poké', 'poke'])) {
        sub = kies('hoofdgerecht-rijst');
      } else if (heeft(naam, ['stoof', 'stamppot', 'hachee', 'goulash'])) {
        sub = kies('hoofdgerecht-stoof');
      } else if (heeft(naam, ['ovenschotel', 'uit de oven', 'gegratineerd', 'traybake', 'quiche'])) {
        sub = kies('hoofdgerecht-oven');
      } else if (heeft(naam, ['aardappel', 'krieltjes', 'friet'])) {
        sub = kies('hoofdgerecht-aardappel');
      }
    }
  }
  return (hoofd ?? categorieen.where((k) => k.parentId == null).firstOrNull?.id ?? '', sub);
}

Future<String?> _vraagLink(BuildContext context) async {
  final veld = TextEditingController();
  // Staat er een link op het klembord? Dan alvast invullen.
  try {
    final klembord = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    final link = klembord == null ? null : eersteLink(klembord);
    if (link != null) veld.text = '$link';
  } catch (_) {}
  if (!context.mounted) return null;
  final ingelogd = context.read<AppState>().sync.verbonden;
  final uitkomst = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Website of social media'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: veld,
            autofocus: veld.text.isEmpty,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(hintText: 'Plak hier de link', prefixIcon: Icon(Icons.link)),
            onSubmitted: (t) => Navigator.of(c).pop(t),
          ),
          const SizedBox(height: 12),
          Text(
            'Een receptensite, of een post van TikTok, Instagram, YouTube, Facebook of Pinterest.'
            '${!ingelogd ? (kIsWeb ? '\n\nIn de webapp moet je hiervoor ingelogd zijn bij Synchroniseren.' : '\n\nLog in bij Synchroniseren om ook te laten uitschrijven wat er in een video gezegd wordt.') : ''}',
            style: const TextStyle(fontSize: 13, color: Colors.black54),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('Annuleren')),
        FilledButton(onPressed: () => Navigator.of(c).pop(veld.text), child: const Text('Importeren')),
      ],
    ),
  );
  veld.dispose();
  final t = uitkomst?.trim();
  return t == null || t.isEmpty ? null : t;
}

Future<ImageSource?> _kiesFotoBron(BuildContext context) => showModalBottomSheet<ImageSource>(
  context: context,
  showDragHandle: true,
  builder: (c) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.photo_camera_outlined),
          title: const Text('Foto maken'),
          subtitle: const Text('Van een kookboek, tijdschrift of handgeschreven recept'),
          onTap: () => Navigator.of(c).pop(ImageSource.camera),
        ),
        ListTile(
          leading: const Icon(Icons.photo_library_outlined),
          title: const Text('Kies uit je foto\'s'),
          subtitle: const Text('Ook een schermafbeelding werkt'),
          onTap: () => Navigator.of(c).pop(ImageSource.gallery),
        ),
        const SizedBox(height: 8),
      ],
    ),
  ),
);

class _TekstScherm extends StatefulWidget {
  const _TekstScherm({this.bron = '', this.doel});
  final ImportDoel? doel;

  /// De link van het recept (als een site de app weigerde); komt in het veld Bron.
  final String bron;
  @override
  State<_TekstScherm> createState() => _TekstSchermState();
}

class _TekstSchermState extends State<_TekstScherm> {
  final _tekst = TextEditingController();

  @override
  void dispose() {
    _tekst.dispose();
    super.dispose();
  }

  Future<void> _plak() async {
    final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (t != null && t.trim().isNotEmpty) setState(() => _tekst.text = t);
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.watch<AppState>().accent;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recept uit tekst', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.bron.isNotEmpty
                    // Via een website die de app niet binnenliet.
                    ? 'Kopieer op de website de ingrediënten en de bereiding (samen, of na elkaar) en plak '
                          'ze hieronder. Alleen het recept werkt het best: verhalen en reacties eromheen kun je '
                          'weglaten. De app herkent de naam, ingrediënten en stappen; daarna kun je alles nog '
                          'nalopen.'
                    : 'Plak een recept uit een e-mail, bericht of document. De app herkent de naam, '
                          'ingrediënten en stappen; daarna kun je alles nog nalopen.',
                style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: TextField(
                  controller: _tekst,
                  onChanged: (_) => setState(() {}),
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: InputDecoration(
                    hintText:
                        'Pasta pesto\n\nIngrediënten:\n300 g pasta\n4 el pesto\n…\n\nBereiding:\n1. Kook de pasta…',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  OutlinedButton.icon(
                    onPressed: _plak,
                    icon: const Icon(Icons.content_paste),
                    label: const Text('Plakken'),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: accent),
                    onPressed: _tekst.text.trim().isEmpty
                        ? null
                        : () =>
                              importeerTekst(context, _tekst.text, vervang: true, bron: widget.bron, doel: widget.doel),
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('Herkennen'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
