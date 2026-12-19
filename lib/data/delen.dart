// Recepten delen als link naar de webapp.
//
// De deler zet via de server (SyncDienst.deelRecept) een kopie van het recept klaar.
// De link bevat alleen de willekeurige id van die kopie: <webapp>?recept=<id>.
// Iedereen met de link kan dat ene recept ophalen, zonder account.

import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'models.dart';
import 'sync.dart' show normaliseerServer;

/// Waar een deellink naar wijst.
class DeelLink {
  const DeelLink({required this.server, required this.id});
  final String server;
  final String id;

  static final _geldigeId = RegExp(r'^[a-z0-9]{10,30}$');

  /// Leest een deellink; null als het er geen is.
  static DeelLink? uitLink(String tekst, {required String standaardServer}) {
    final uri = Uri.tryParse(tekst.trim());
    final id = uri?.queryParameters['recept'];
    if (id == null || !_geldigeId.hasMatch(id)) return null;
    final server = uri!.queryParameters['server'];
    return DeelLink(server: normaliseerServer(server == null || server.isEmpty ? standaardServer : server), id: id);
  }

  String alsLink(String webapp, {required String standaardServer}) => Uri.parse(webapp)
      .replace(
        queryParameters: {
          if (normaliseerServer(server) != normaliseerServer(standaardServer)) 'server': server,
          'recept': id,
        },
      )
      .toString();
}

/// Wat er van een recept gedeeld wordt: het recept zonder persoonlijke zaken
/// (favoriet, foto-pad), plus de namen van de categorie, zodat de ontvanger die
/// bij zijn eigen categorieën kan zoeken.
Map<String, Object?> deelGegevens(Recipe recept, {String? categorieNaam, String? subcategorieNaam}) => {
  ...recept.toJson()..removeWhere((k, _) => k == 'favoriet' || k == 'fotoPad' || k == 'aangemaakt'),
  'categorieNaam': ?categorieNaam,
  'subcategorieNaam': ?subcategorieNaam,
};

/// Een opgehaald gedeeld recept.
class GedeeldRecept {
  const GedeeldRecept({required this.recept, this.categorieNaam, this.subcategorieNaam, this.foto});

  /// Het recept met een nieuwe id; categorie nog die van de deler.
  final Recipe recept;
  final String? categorieNaam;
  final String? subcategorieNaam;
  final Uint8List? foto;

  /// Het recept met de categorie die bij de eigen categorieën past: zelfde id,
  /// anders zelfde naam, anders de eerste.
  Recipe metCategorieUit(List<Category> categorieen) {
    final hoofd = categorieen.where((c) => c.isHoofdcategorie).toList();
    Category? zoek(Iterable<Category> lijst, String? id, String? naam) =>
        lijst.where((c) => c.id == id).firstOrNull ??
        lijst.where((c) => naam != null && c.naam.toLowerCase() == naam.toLowerCase()).firstOrNull;
    final cat = zoek(hoofd, recept.categorieId, categorieNaam) ?? hoofd.firstOrNull;
    final sub = cat == null
        ? null
        : zoek(categorieen.where((c) => c.parentId == cat.id), recept.subcategorieId, subcategorieNaam);
    return Recipe(
      naam: recept.naam,
      categorieId: cat?.id ?? recept.categorieId,
      subcategorieId: sub?.id,
      personen: recept.personen,
      tijdSnijden: recept.tijdSnijden,
      tijdKoken: recept.tijdKoken,
      tijdBakken: recept.tijdBakken,
      ingredienten: recept.ingredienten,
      stappen: recept.stappen,
      lekkerErbij: recept.lekkerErbij,
      bron: recept.bron,
      voeding: recept.voeding,
    );
  }
}

/// Het recept achter een deellink niet (meer) te vinden.
class NietGedeeld implements Exception {
  const NietGedeeld();
}

/// Haalt een gedeeld recept op. Gooit [NietGedeeld] als de link niet (meer) werkt.
Future<GedeeldRecept> haalGedeeldRecept(DeelLink link, {http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final basis = '${link.server}/api/collections/gedeelde_recepten/records/${link.id}';
    final antwoord = await c.get(Uri.parse(basis)).timeout(const Duration(seconds: 20));
    if (antwoord.statusCode == 404 || antwoord.statusCode == 400) throw const NietGedeeld();
    if (antwoord.statusCode != 200) throw Exception('Server antwoordt ${antwoord.statusCode}');
    final record = jsonDecode(utf8.decode(antwoord.bodyBytes)) as Map<String, Object?>;
    final data = Map<String, Object?>.from(record['data'] as Map? ?? {});
    final bestand = record['foto'] as String? ?? '';
    Uint8List? foto;
    if (bestand.isNotEmpty) {
      try {
        final f = await c
            .get(Uri.parse('${link.server}/api/files/gedeelde_recepten/${link.id}/${Uri.encodeComponent(bestand)}'))
            .timeout(const Duration(seconds: 30));
        if (f.statusCode == 200) foto = f.bodyBytes;
      } catch (_) {
        // Zonder foto is het recept ook te lezen.
      }
    }
    return GedeeldRecept(
      recept: Recipe.fromJson('gedeeld-${link.id}', data),
      categorieNaam: data['categorieNaam'] as String?,
      subcategorieNaam: data['subcategorieNaam'] as String?,
      foto: foto,
    );
  } finally {
    if (client == null) c.close();
  }
}
