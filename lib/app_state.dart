/// De toestand van de app: recepten, categorieën en instellingen in het geheugen,
/// en elke wijziging direct bewaard in de database.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast.dart';

import 'data/backup.dart';
import 'data/backup_map.dart';
import 'data/fotozoeker.dart';
import 'data/sync.dart';
import 'data/models.dart';
import 'data/repositories.dart';
import 'data/seed.dart';
import 'theme.dart';

class AppState extends ChangeNotifier {
  AppState(this._db, {FotoZoeker? fotoZoeker})
    : fotoZoeker = fotoZoeker ?? FotoZoeker(),
      _recepten = RecipeRepository(_db),
      _categorieen = CategoryRepository(_db),
      _instellingen = SettingsRepository(_db),
      _fotoOpslag = PhotoRepository(_db),
      _plannerOpslag = PlannerRepository(_db);

  final Database _db;
  final FotoZoeker fotoZoeker;

  /// Synchroniseren met de eigen server (alleen actief na inloggen).
  late final SyncDienst sync = SyncDienst(_db, naOntvangen: laad);
  final RecipeRepository _recepten;
  final CategoryRepository _categorieen;
  final SettingsRepository _instellingen;
  final PhotoRepository _fotoOpslag;
  final PlannerRepository _plannerOpslag;

  List<Recipe> recepten = [];
  List<Category> categorieen = [];
  int accentIndex = 0;
  DateTime? laatsteBackup;

  /// Android: de map voor de maandelijkse back-up (null = niet ingesteld).
  String? backupMap;
  String? backupMapNaam;
  DateTime? _eersteGebruik;
  DateTime? _herinnerNa;

  /// Weekplanner: per dag ("2026-12-12") de recept-id's.
  Map<String, List<String>> planning = {};

  /// Foto per recept-id.
  Map<String, Uint8List> fotos = {};

  Uint8List? foto(String receptId) => fotos[receptId];

  /// Fotograaf van gezochte foto's, per recept-id.
  Map<String, FotoBron> fotoBronnen = {};

  Color get accent => accentKleuren[accentIndex].kleur;

  List<Category> get hoofdcategorieen => [
    for (final c in categorieen)
      if (c.isHoofdcategorie) c,
  ];

  List<Category> subcategorieenVan(String id) => [
    for (final c in categorieen)
      if (c.parentId == id) c,
  ];

  Category? categorie(String? id) {
    for (final c in categorieen) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<Recipe> receptenIn(String categorieId, {String? subcategorieId}) => [
    for (final r in recepten)
      if (r.categorieId == categorieId && (subcategorieId == null || r.subcategorieId == subcategorieId)) r,
  ];

  /// Zoekt op naam, ingrediënt en soort gerecht (categorie of subcategorie).
  List<Recipe> zoek(String term) {
    final t = term.trim().toLowerCase();
    if (t.isEmpty) return [];
    return [
      for (final r in recepten)
        if (r.naam.toLowerCase().contains(t) ||
            r.ingredienten.any((i) => i.naam.toLowerCase().contains(t)) ||
            (categorie(r.categorieId)?.naam.toLowerCase().contains(t) ?? false) ||
            (categorie(r.subcategorieId)?.naam.toLowerCase().contains(t) ?? false))
          r,
    ];
  }

  Future<void> laad() async {
    await _categorieen.seedIfEmpty();
    categorieen = await _categorieen.all();
    recepten = await _recepten.all();
    fotos = await _fotoOpslag.all();
    fotoBronnen = {for (final e in (await _fotoOpslag.bronnen()).entries) e.key: FotoBron.fromJson(e.value)};
    recepten.sort((a, b) => a.naam.toLowerCase().compareTo(b.naam.toLowerCase()));
    final index = await _instellingen.accentIndex();
    accentIndex = index.clamp(0, accentKleuren.length - 1);
    laatsteBackup = await _instellingen.laatsteBackup();
    backupMap = await _instellingen.lees('backupMap') as String?;
    backupMapNaam = await _instellingen.lees('backupMapNaam') as String?;
    _herinnerNa = DateTime.tryParse(await _instellingen.lees('herinnerNa') as String? ?? '');
    _eersteGebruik = DateTime.tryParse(await _instellingen.lees('eersteGebruik') as String? ?? '');
    if (_eersteGebruik == null) {
      _eersteGebruik = DateTime.now();
      await _instellingen.schrijf('eersteGebruik', _eersteGebruik!.toIso8601String());
    }
    planning = await _plannerOpslag.all();
    await _migreer();
    notifyListeners();
  }

  /// Kleine aanpassingen aan bestaande gegevens na een update (elk maar één keer).
  Future<void> _migreer() async {
    if (await _instellingen.lees('migratieHapjes') == null) {
      final snacks = categorie('snacks');
      if (snacks != null && snacks.naam == 'Snacks') await hernoemCategorie('snacks', 'Hapjes');
      await _instellingen.schrijf('migratieHapjes', true);
    }
  }

  Future<void> kiesAccent(int index) async {
    accentIndex = index;
    notifyListeners();
    await _instellingen.setAccentIndex(index);
  }

  Future<void> bewaar(Recipe recept) async {
    await _recepten.save(recept);
    recepten = [
      for (final r in recepten)
        if (r.id != recept.id) r,
      recept,
    ]..sort((a, b) => a.naam.toLowerCase().compareTo(b.naam.toLowerCase()));
    notifyListeners();
  }

  Future<void> verwijder(String id) async {
    await _recepten.delete(id);
    await _fotoOpslag.delete(id);
    fotos.remove(id);
    fotoBronnen.remove(id);
    for (final dag in [...planning.keys]) {
      if (planning[dag]!.contains(id)) await _zetDag(dag, [...planning[dag]!]..remove(id));
    }
    recepten = [
      for (final r in recepten)
        if (r.id != id) r,
    ];
    notifyListeners();
  }

  /// Zet of verwijdert (bij null) de foto van een recept.
  /// [bron]: van wie de foto is (bij een gezochte foto); null bij een eigen foto.
  Future<void> zetFoto(String receptId, Uint8List? bytes, {FotoBron? bron}) async {
    if (bytes == null) {
      await _fotoOpslag.delete(receptId);
      fotos = {...fotos}..remove(receptId);
      fotoBronnen = {...fotoBronnen}..remove(receptId);
    } else {
      await _fotoOpslag.save(receptId, bytes);
      await _fotoOpslag.zetBron(receptId, bron?.toJson());
      fotos = {...fotos, receptId: bytes};
      fotoBronnen = {...fotoBronnen}..remove(receptId);
      if (bron != null) fotoBronnen[receptId] = bron;
    }
    notifyListeners();
  }

  /// Zoekt een passende foto voor een recept zonder foto. Geeft true als het lukte.
  Future<bool> zoekFotoVoor(String receptId) async {
    final r = recepten.where((x) => x.id == receptId).firstOrNull;
    if (r == null || fotos.containsKey(receptId)) return false;
    final soort = categorie(r.subcategorieId)?.naam ?? categorie(r.categorieId)?.naam;
    final treffer = await fotoZoeker.besteVoor(r, soortNaam: soort);
    if (treffer == null) return false;
    final bytes = await fotoZoeker.download(treffer);
    // Intussen zelf een foto gekozen of het recept verwijderd? Dan niets doen.
    if (fotos.containsKey(receptId) || !recepten.any((x) => x.id == receptId)) return false;
    await zetFoto(
      receptId,
      bytes,
      bron: FotoBron(fotograaf: treffer.fotograaf, pagina: treffer.pagina),
    );
    return true;
  }

  /// Zoekt foto's voor alle recepten zonder foto; geeft het aantal gevonden foto's.
  Future<int> zoekFotosVoorAlle({void Function(int klaar, int totaal)? voortgang}) async {
    final zonder = [
      for (final r in recepten)
        if (!fotos.containsKey(r.id)) r.id,
    ];
    var gevonden = 0;
    for (var i = 0; i < zonder.length; i++) {
      try {
        if (await zoekFotoVoor(zonder[i])) gevonden++;
      } catch (_) {
        // Eén mislukte zoekopdracht stopt de rest niet.
      }
      voortgang?.call(i + 1, zonder.length);
    }
    return gevonden;
  }

  // ---- Categorieën beheren ----

  int _volgendeVolgorde(String? parentId) {
    var max = -1;
    for (final c in categorieen) {
      if (c.parentId == parentId && c.volgorde > max) max = c.volgorde;
    }
    return max + 1;
  }

  void _sorteerCategorieen() => categorieen.sort((a, b) => a.volgorde.compareTo(b.volgorde));

  /// Voegt een (sub)categorie toe en geeft die terug.
  Future<Category> voegCategorieToe(String naam, {String? parentId}) async {
    final c = Category(id: nieuweId(), naam: naam.trim(), parentId: parentId, volgorde: _volgendeVolgorde(parentId));
    await _categorieen.save(c);
    categorieen = [...categorieen, c];
    _sorteerCategorieen();
    notifyListeners();
    return c;
  }

  Future<void> hernoemCategorie(String id, String naam) async {
    final c = categorie(id);
    if (c == null) return;
    final nieuw = c.copyWith(naam: naam.trim());
    await _categorieen.save(nieuw);
    categorieen = [for (final x in categorieen) x.id == id ? nieuw : x];
    notifyListeners();
  }

  /// Zet de categorieën (alle met dezelfde bovencategorie) in de gegeven volgorde.
  Future<void> herschikCategorieen(List<String> ids) async {
    final nieuw = <Category>[
      for (var i = 0; i < ids.length; i++)
        if (categorie(ids[i]) case final c?) c.copyWith(volgorde: i),
    ];
    await _categorieen.saveAll(nieuw);
    final perId = {for (final c in nieuw) c.id: c};
    categorieen = [for (final c in categorieen) perId[c.id] ?? c];
    _sorteerCategorieen();
    notifyListeners();
  }

  /// Aantal recepten dat onder deze (sub)categorie valt.
  int aantalRecepten(String categorieId) =>
      recepten.where((r) => r.categorieId == categorieId || r.subcategorieId == categorieId).length;

  /// Verwijdert een categorie met haar subcategorieën. Recepten erin gaan naar
  /// [verplaatsNaar]; bij een subcategorie blijven ze in de hoofdcategorie.
  Future<void> verwijderCategorie(String id, {String? verplaatsNaar}) async {
    final c = categorie(id);
    if (c == null) return;
    final weg = {id, for (final s in subcategorieenVan(id)) s.id};
    for (final r in [...recepten]) {
      if (c.isHoofdcategorie && r.categorieId == id) {
        if (verplaatsNaar == null) throw StateError('Kies waar de recepten heen moeten.');
        await bewaar(r.verplaatst(verplaatsNaar, null));
      } else if (!c.isHoofdcategorie && r.subcategorieId == id) {
        await bewaar(r.verplaatst(r.categorieId, null));
      }
    }
    for (final w in weg) {
      await _categorieen.delete(w);
    }
    categorieen = [
      for (final x in categorieen)
        if (!weg.contains(x.id)) x,
    ];
    notifyListeners();
  }

  // ---- Weekplanner ----

  Future<void> _zetDag(String dag, List<String> ids) async {
    await _plannerOpslag.zet(dag, ids);
    planning = {...planning};
    ids.isEmpty ? planning.remove(dag) : planning[dag] = ids;
    notifyListeners();
  }

  /// De recepten die op [dag] gepland staan.
  List<Recipe> geplandOp(DateTime dag) {
    final perId = {for (final r in recepten) r.id: r};
    return [for (final id in planning[dagSleutel(dag)] ?? const <String>[]) ?perId[id]];
  }

  /// Recepten die de afgelopen twee weken gepland stonden (voor afwisseling).
  Set<String> recentGepland([DateTime? nu]) {
    final vandaag = nu ?? DateTime.now();
    return {
      for (var i = 1; i <= 14; i++) ...?planning[dagSleutel(DateTime(vandaag.year, vandaag.month, vandaag.day - i))],
    };
  }

  Future<void> zetInPlanner(DateTime dag, String receptId) async {
    final ids = [...?planning[dagSleutel(dag)]];
    if (!ids.contains(receptId)) await _zetDag(dagSleutel(dag), [...ids, receptId]);
  }

  Future<void> haalUitPlanner(DateTime dag, String receptId) =>
      _zetDag(dagSleutel(dag), [...?planning[dagSleutel(dag)]]..remove(receptId));

  // ---- Back-up ----

  /// Herinnering om een back-up te maken: als er geen automatische back-up is en
  /// de laatste meer dan een maand oud is (of nog nooit, na een week gebruik).
  bool get backupHerinnering {
    if (recepten.isEmpty || backupMap != null) return false;
    final nu = DateTime.now();
    if (_herinnerNa != null && nu.isBefore(_herinnerNa!)) return false;
    final laatste = laatsteBackup;
    if (laatste != null) return backupNodig(laatste, nu);
    return _eersteGebruik != null && nu.difference(_eersteGebruik!).inDays >= 7;
  }

  /// "Later": een week niet meer herinneren.
  Future<void> herinnerLater() async {
    _herinnerNa = DateTime.now().add(const Duration(days: 7));
    await _instellingen.schrijf('herinnerNa', _herinnerNa!.toIso8601String());
    notifyListeners();
  }

  Future<void> zetBackupMap(String? map, String? naam) async {
    backupMap = map;
    backupMapNaam = naam;
    await _instellingen.schrijf('backupMap', map);
    await _instellingen.schrijf('backupMapNaam', naam);
    notifyListeners();
  }

  /// Maakt de maandelijkse back-up in de gekozen map en ruimt oude op.
  /// [altijd]: ook als de laatste nog geen maand oud is. Geeft true als er een is gemaakt.
  Future<bool> automatischeBackup({bool altijd = false}) async {
    final map = backupMap;
    if (map == null || !automatischeBackupMogelijk) return false;
    if (!altijd && !backupNodig(laatsteBackup, DateTime.now())) return false;
    if (!await BackupMap.heeftToegang(map)) return false;
    final tekst = await maakBackupTekst();
    await BackupMap.schrijf(map, backupBestandsnaam(DateTime.now()), Uint8List.fromList(utf8.encode(tekst)));
    for (final oud in oudeBackups(await BackupMap.bestanden(map))) {
      await BackupMap.verwijder(map, oud);
    }
    await backupGemaakt();
    return true;
  }

  Future<String> maakBackupTekst() => maakBackup(_db);

  Future<void> backupGemaakt() async {
    laatsteBackup = DateTime.now();
    await _instellingen.setLaatsteBackup(laatsteBackup!);
    notifyListeners();
  }

  Future<void> zetTerug(BackupInhoud inhoud, {required bool vervangen}) async {
    await zetBackupTerug(_db, inhoud, vervangen: vervangen);
    await laad();
  }

  /// Voegt de voorbeeldrecepten toe; geeft het aantal nieuw toegevoegde terug.
  Future<int> voegVoorbeeldenToe() async {
    final bestaand = {for (final r in recepten) r.naam};
    var aantal = 0;
    for (final r in voorbeeldRecepten()) {
      if (bestaand.contains(r.naam)) continue;
      await bewaar(r);
      aantal++;
    }
    return aantal;
  }
}

/// "15 min", "1 uur 30 min", "8 uur".
String tijdTekst(int minuten) {
  if (minuten <= 0) return '–';
  if (minuten < 60) return '$minuten min';
  final u = minuten ~/ 60, m = minuten % 60;
  return m == 0 ? '$u uur' : '$u uur $m min';
}

/// "2026-12-12"
String dagSleutel(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';
