/// De toestand van de app: recepten, categorieën en instellingen in het geheugen,
/// en elke wijziging direct bewaard in de database.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast.dart';

import 'data/backup.dart';
import 'data/models.dart';
import 'data/repositories.dart';
import 'data/seed.dart';
import 'theme.dart';

class AppState extends ChangeNotifier {
  AppState(this._db)
    : _recepten = RecipeRepository(_db),
      _categorieen = CategoryRepository(_db),
      _instellingen = SettingsRepository(_db),
      _fotoOpslag = PhotoRepository(_db);

  final Database _db;
  final RecipeRepository _recepten;
  final CategoryRepository _categorieen;
  final SettingsRepository _instellingen;
  final PhotoRepository _fotoOpslag;

  List<Recipe> recepten = [];
  List<Category> categorieen = [];
  int accentIndex = 0;
  DateTime? laatsteBackup;

  /// Foto per recept-id.
  Map<String, Uint8List> fotos = {};

  Uint8List? foto(String receptId) => fotos[receptId];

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
    recepten.sort((a, b) => a.naam.toLowerCase().compareTo(b.naam.toLowerCase()));
    final index = await _instellingen.accentIndex();
    accentIndex = index.clamp(0, accentKleuren.length - 1);
    laatsteBackup = await _instellingen.laatsteBackup();
    notifyListeners();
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
    recepten = [
      for (final r in recepten)
        if (r.id != id) r,
    ];
    notifyListeners();
  }

  /// Zet of verwijdert (bij null) de foto van een recept.
  Future<void> zetFoto(String receptId, Uint8List? bytes) async {
    if (bytes == null) {
      await _fotoOpslag.delete(receptId);
      fotos = {...fotos}..remove(receptId);
    } else {
      await _fotoOpslag.save(receptId, bytes);
      fotos = {...fotos, receptId: bytes};
    }
    notifyListeners();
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

  // ---- Back-up ----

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
