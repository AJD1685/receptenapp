/// Lezen en schrijven van recepten, categorieën en instellingen.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:sembast/sembast.dart';

import 'models.dart';
import 'seed.dart';

final _recepten = stringMapStoreFactory.store('recepten');
final _categorieen = stringMapStoreFactory.store('categorieen');
final _instellingen = StoreRef<String, Object?>('instellingen');

/// Foto's apart van de recepten, als base64-tekst per recept-id.
/// Zo werkt het hetzelfde op Android en in de webapp.
final _fotos = StoreRef<String, String>('fotos');
final _fotoBronnen = StoreRef<String, Map<String, Object?>>('fotobronnen');

class RecipeRepository {
  RecipeRepository(this._db);
  final Database _db;

  Future<List<Recipe>> all() async {
    final records = await _recepten.find(_db);
    return [for (final r in records) Recipe.fromJson(r.key, r.value)];
  }

  Future<void> save(Recipe recipe) => _recepten.record(recipe.id).put(_db, recipe.toJson());

  Future<void> delete(String id) => _recepten.record(id).delete(_db);
}

class CategoryRepository {
  CategoryRepository(this._db);
  final Database _db;

  Future<List<Category>> all() async {
    final records = await _categorieen.find(_db, finder: Finder(sortOrders: [SortOrder('volgorde')]));
    return [for (final r in records) Category.fromJson(r.key, r.value)];
  }

  Future<void> save(Category c) => _categorieen.record(c.id).put(_db, c.toJson());

  Future<void> delete(String id) => _categorieen.record(id).delete(_db);

  /// Bewaart meerdere categorieën in één keer (bijv. na herschikken).
  Future<void> saveAll(Iterable<Category> lijst) => _db.transaction((txn) async {
    for (final c in lijst) {
      await _categorieen.record(c.id).put(txn, c.toJson());
    }
  });

  /// Zet de standaardcategorieën klaar bij de allereerste start.
  Future<void> seedIfEmpty() async {
    if (await _categorieen.count(_db) > 0) return;
    await _db.transaction((txn) async {
      for (final c in standaardCategorieen) {
        await _categorieen.record(c.id).put(txn, c.toJson());
      }
    });
  }
}

class SettingsRepository {
  SettingsRepository(this._db);
  final Database _db;

  Future<int> accentIndex() async => (await _instellingen.record('accent').get(_db) as int?) ?? 0;

  Future<void> setAccentIndex(int index) => _instellingen.record('accent').put(_db, index);

  Future<Object?> lees(String sleutel) => _instellingen.record(sleutel).get(_db);

  Future<void> schrijf(String sleutel, Object? waarde) =>
      waarde == null ? _instellingen.record(sleutel).delete(_db) : _instellingen.record(sleutel).put(_db, waarde);

  Future<DateTime?> laatsteBackup() async =>
      DateTime.tryParse(await _instellingen.record('laatsteBackup').get(_db) as String? ?? '');

  Future<void> setLaatsteBackup(DateTime moment) =>
      _instellingen.record('laatsteBackup').put(_db, moment.toIso8601String());
}

class PhotoRepository {
  PhotoRepository(this._db);
  final Database _db;

  Future<Map<String, Uint8List>> all() async {
    final records = await _fotos.find(_db);
    return {for (final r in records) r.key: base64Decode(r.value)};
  }

  Future<void> save(String receptId, Uint8List bytes) => _fotos.record(receptId).put(_db, base64Encode(bytes));

  Future<void> delete(String receptId) async {
    await _fotos.record(receptId).delete(_db);
    await _fotoBronnen.record(receptId).delete(_db);
  }

  /// Van wie een gezochte foto is (fotograaf en pagina); eigen foto's hebben er geen.
  Future<Map<String, Map<String, Object?>>> bronnen() async {
    final records = await _fotoBronnen.find(_db);
    return {for (final r in records) r.key: r.value};
  }

  Future<void> zetBron(String receptId, Map<String, Object?>? bron) =>
      bron == null ? _fotoBronnen.record(receptId).delete(_db) : _fotoBronnen.record(receptId).put(_db, bron);
}

/// De stores die in een back-up gaan.
final backupStores = <String, StoreRef<String, Object?>>{
  'recepten': StoreRef<String, Object?>('recepten'),
  'categorieen': StoreRef<String, Object?>('categorieen'),
  'fotos': StoreRef<String, Object?>('fotos'),
  'fotobronnen': StoreRef<String, Object?>('fotobronnen'),
  'instellingen': StoreRef<String, Object?>('instellingen'),
  'planner': StoreRef<String, Object?>('planner'),
};

/// De weekplanner: per datum ("2026-12-12") de id's van de geplande recepten.
final _planner = StoreRef<String, List<Object?>>('planner');

class PlannerRepository {
  PlannerRepository(this._db);
  final Database _db;

  Future<Map<String, List<String>>> all() async {
    final records = await _planner.find(_db);
    return {for (final r in records) r.key: r.value.cast<String>()};
  }

  Future<void> zet(String dag, List<String> ids) =>
      ids.isEmpty ? _planner.record(dag).delete(_db) : _planner.record(dag).put(_db, ids);
}
