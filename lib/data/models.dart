/// Gegevensmodellen van de app: recepten, ingrediënten en categorieën.
library;

import 'dart:math';

final _random = Random();

/// Maakt een unieke id, bijvoorbeeld voor een nieuw recept.
String nieuweId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${_random.nextInt(1 << 20).toRadixString(36)}';

Map<String, Object?> _map(Object? v) => v is Map ? Map<String, Object?>.from(v) : <String, Object?>{};

List<Object?> _list(Object? v) => v is List ? List<Object?>.from(v) : const [];

int _int(Object? v, [int standaard = 0]) => v is num ? v.toInt() : standaard;

class Ingredient {
  const Ingredient({this.hoeveelheid, this.eenheid = '', required this.naam});

  /// Hoeveelheid voor het oorspronkelijke aantal personen; null = "naar smaak".
  final double? hoeveelheid;
  final String eenheid;
  final String naam;

  Map<String, Object?> toJson() => {'hoeveelheid': hoeveelheid, 'eenheid': eenheid, 'naam': naam};

  factory Ingredient.fromJson(Map<String, Object?> json) => Ingredient(
    hoeveelheid: (json['hoeveelheid'] as num?)?.toDouble(),
    eenheid: json['eenheid'] as String? ?? '',
    naam: json['naam'] as String? ?? '',
  );
}

class Recipe {
  Recipe({
    String? id,
    required this.naam,
    required this.categorieId,
    this.subcategorieId,
    this.personen = 4,
    this.tijdSnijden = 0,
    this.tijdKoken = 0,
    this.tijdBakken = 0,
    this.ingredienten = const [],
    this.stappen = const [],
    this.lekkerErbij = '',
    this.bron = '',
    this.fotoPad,
    this.favoriet = false,
    this.voeding = const {},
    DateTime? aangemaakt,
    DateTime? gewijzigd,
  }) : id = id ?? nieuweId(),
       aangemaakt = aangemaakt ?? DateTime.now(),
       gewijzigd = gewijzigd ?? aangemaakt ?? DateTime.now();

  final String id;
  final String naam;
  final String categorieId;
  final String? subcategorieId;
  final int personen;
  final int tijdSnijden;
  final int tijdKoken;
  final int tijdBakken;
  final List<Ingredient> ingredienten;
  final List<String> stappen;
  final String lekkerErbij;
  final String bron;
  final String? fotoPad;
  final bool favoriet;

  /// Voedingswaarde per portie, bijv. {'energie': 459, 'eiwit': 14}.
  final Map<String, double> voeding;
  final DateTime aangemaakt;
  final DateTime gewijzigd;

  /// Totale bereidingstijd: snijden + koken + bakken, in minuten.
  int get totaleTijd => tijdSnijden + tijdKoken + tijdBakken;

  /// Hetzelfde recept in een andere (sub)categorie.
  Recipe verplaatst(String categorieId, String? subcategorieId) => Recipe(
    id: id,
    naam: naam,
    categorieId: categorieId,
    subcategorieId: subcategorieId,
    personen: personen,
    tijdSnijden: tijdSnijden,
    tijdKoken: tijdKoken,
    tijdBakken: tijdBakken,
    ingredienten: ingredienten,
    stappen: stappen,
    lekkerErbij: lekkerErbij,
    bron: bron,
    fotoPad: fotoPad,
    favoriet: favoriet,
    voeding: voeding,
    aangemaakt: aangemaakt,
    gewijzigd: DateTime.now(),
  );

  Recipe copyWith({bool? favoriet, String? lekkerErbij}) => Recipe(
    id: id,
    naam: naam,
    categorieId: categorieId,
    subcategorieId: subcategorieId,
    personen: personen,
    tijdSnijden: tijdSnijden,
    tijdKoken: tijdKoken,
    tijdBakken: tijdBakken,
    ingredienten: ingredienten,
    stappen: stappen,
    lekkerErbij: lekkerErbij ?? this.lekkerErbij,
    bron: bron,
    fotoPad: fotoPad,
    favoriet: favoriet ?? this.favoriet,
    voeding: voeding,
    aangemaakt: aangemaakt,
    gewijzigd: DateTime.now(),
  );

  Map<String, Object?> toJson() => {
    'naam': naam,
    'categorieId': categorieId,
    'subcategorieId': subcategorieId,
    'personen': personen,
    'tijdSnijden': tijdSnijden,
    'tijdKoken': tijdKoken,
    'tijdBakken': tijdBakken,
    'ingredienten': [for (final i in ingredienten) i.toJson()],
    'stappen': stappen,
    'lekkerErbij': lekkerErbij,
    'bron': bron,
    'fotoPad': fotoPad,
    'favoriet': favoriet,
    'voeding': voeding,
    'aangemaakt': aangemaakt.toIso8601String(),
    'gewijzigd': gewijzigd.toIso8601String(),
  };

  factory Recipe.fromJson(String id, Map<String, Object?> json) => Recipe(
    id: id,
    naam: json['naam'] as String? ?? '',
    categorieId: json['categorieId'] as String? ?? '',
    subcategorieId: json['subcategorieId'] as String?,
    personen: _int(json['personen'], 4),
    tijdSnijden: _int(json['tijdSnijden']),
    tijdKoken: _int(json['tijdKoken']),
    tijdBakken: _int(json['tijdBakken']),
    ingredienten: [for (final i in _list(json['ingredienten'])) Ingredient.fromJson(_map(i))],
    stappen: [for (final s in _list(json['stappen'])) '$s'],
    lekkerErbij: json['lekkerErbij'] as String? ?? '',
    bron: json['bron'] as String? ?? '',
    fotoPad: json['fotoPad'] as String?,
    favoriet: json['favoriet'] as bool? ?? false,
    voeding: {
      for (final e in _map(json['voeding']).entries)
        if (e.value is num) e.key: (e.value as num).toDouble(),
    },
    aangemaakt: DateTime.tryParse(json['aangemaakt'] as String? ?? ''),
    gewijzigd: DateTime.tryParse(json['gewijzigd'] as String? ?? ''),
  );
}

class Category {
  const Category({required this.id, required this.naam, this.parentId, this.volgorde = 0});

  final String id;
  final String naam;

  /// Hoofdcategorie waar dit een subcategorie van is; null = hoofdcategorie.
  final String? parentId;
  final int volgorde;

  Category copyWith({String? naam, int? volgorde}) =>
      Category(id: id, naam: naam ?? this.naam, parentId: parentId, volgorde: volgorde ?? this.volgorde);

  bool get isHoofdcategorie => parentId == null;

  Map<String, Object?> toJson() => {'naam': naam, 'parentId': parentId, 'volgorde': volgorde};

  factory Category.fromJson(String id, Map<String, Object?> json) => Category(
    id: id,
    naam: json['naam'] as String? ?? '',
    parentId: json['parentId'] as String?,
    volgorde: _int(json['volgorde']),
  );
}
