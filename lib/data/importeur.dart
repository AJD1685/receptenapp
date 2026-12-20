/// Haalt recepten binnen van een link (website of social media), uit tekst,
/// een foto of een PDF, en maakt er een [Concept] van om te controleren.
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;

import 'importeren.dart';
import 'sync.dart';
import 'tekstherkenning.dart';

/// Een begrijpelijke melding als importeren niet lukt.
class ImportFout implements Exception {
  const ImportFout(this.melding);
  final String melding;
  @override
  String toString() => melding;
}

/// De website houdt verzoeken van apps en servers tegen (beveiliging tegen robots).
/// Dan kan de gebruiker de tekst van het recept zelf kopiëren en plakken.
class SiteWeigert extends ImportFout {
  const SiteWeigert(this.link) : super('Deze website laat de app niet binnen.');

  /// De link van het recept, voor het veld Bron.
  final String link;
}

class ImportResultaat {
  const ImportResultaat(this.concept, {this.foto, this.melding});
  final Concept concept;
  final Uint8List? foto;

  /// Een opmerking voor de gebruiker, bijv. "Geen ingrediënten gevonden".
  final String? melding;
}

/// Melding als de webapp een foto of PDF wil lezen, maar je niet bent ingelogd.
const inloggenVoorFotos = "Foto's en PDF's lezen kan in de webapp als je bent ingelogd bij Synchroniseren.";

/// Zet het antwoord van de server (Windows-tekstherkenning, zie server/pb_hooks/foto.ps1)
/// om in regels zoals de tekstherkenning op Android ze geeft: per pagina een lijst regels.
List<List<OcrRegel>> regelsVanServer(Map<dynamic, dynamic> antwoord) => [
  for (final p in _ruweRegels(antwoord)) _nummersErbij(p),
];

/// Windows leest een stapnummer met ruimte erachter als losse regel, zonder punt
/// ("1" en "Verwarm de oven…"). Zet die weer samen tot "1. Verwarm de oven…".
List<OcrRegel> _nummersErbij(List<OcrRegel> regels) {
  final over = [...regels];
  for (final nummer in regels) {
    final m = RegExp(r'^(\d{1,2})[.)]?$').firstMatch(nummer.geheel.tekst.trim());
    if (m == null || !over.contains(nummer)) continue;
    final n = nummer.geheel.hoeken;
    final hoogte = n[3].y - n[0].y;
    final midden = (n[0].y + n[3].y) / 2;
    OcrRegel? buur;
    for (final r in over) {
      final h = r.geheel.hoeken;
      final afstand = h[0].x - n[1].x;
      if (identical(r, nummer) || afstand < 0 || afstand > hoogte * 4) continue;
      // Een stap begint met een woord, niet met "5 uur" (tijden naast elkaar).
      if (!RegExp(r"^\p{L}", unicode: true).hasMatch(r.geheel.tekst)) continue;
      if (((h[0].y + h[3].y) / 2 - midden).abs() > hoogte / 2) continue;
      if (buur == null || h[0].x < buur.geheel.hoeken[0].x) buur = r;
    }
    if (buur == null) continue;
    final b = buur.geheel.hoeken;
    final samen = OcrRegel(OcrDeel('${m[1]}. ${buur.geheel.tekst}', [n[0], b[1], b[2], n[3]]), [
      OcrDeel('${m[1]}.', n),
      ...buur.woorden,
    ]);
    over[over.indexOf(buur)] = samen;
    over.remove(nummer);
  }
  return over;
}

List<List<OcrRegel>> _ruweRegels(Map<dynamic, dynamic> antwoord) {
  double getal(Object? o) => (o as num).toDouble();
  List<Point<double>> hoeken(List<dynamic> h) => [for (var i = 0; i < 8; i += 2) Point(getal(h[i]), getal(h[i + 1]))];
  return [
    for (final pagina in (antwoord['paginas'] as List? ?? const []).cast<List<dynamic>>())
      [
        for (final r in pagina.cast<Map<dynamic, dynamic>>())
          OcrRegel(OcrDeel(r['t'] as String, hoeken(r['h'] as List)), [
            for (final w in (r['w'] as List? ?? const []).cast<List<dynamic>>())
              OcrDeel.vak(
                w[0] as String,
                getal(w[1]),
                getal(w[2]),
                getal(w[1]) + getal(w[3]),
                getal(w[2]) + getal(w[4]),
              ),
          ]),
      ],
  ];
}

const _browser =
    'Mozilla/5.0 (Linux; Android 16; Pixel 8a) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/146.0 Mobile Safari/537.36';

class Importeur {
  Importeur(this.sync, {http.Client? client, this.paginaViaBrowser}) : _http = client ?? http.Client();

  final SyncDienst sync;
  final http.Client _http;

  /// Haalt een pagina op met een onzichtbare ingebouwde browser (Android), voor
  /// sites die gewone verzoeken weigeren. Null als dat niet kan.
  Future<String?> Function(Uri url)? paginaViaBrowser;

  // -------------------------------------------------------------------------
  // Ophalen: direct (Android) of via de eigen server (webapp)
  // -------------------------------------------------------------------------

  Uri _serverAdres(String pad, [Map<String, String>? query]) =>
      Uri.parse('${sync.server}$pad').replace(queryParameters: query);

  Map<String, String> get _serverKoppen => {'Authorization': sync.sleutel ?? ''};

  Never _serverFout(http.Response r) {
    String? melding;
    try {
      melding = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['message'] as String?;
    } catch (_) {}
    if (r.statusCode == 401 || r.statusCode == 403) {
      throw const ImportFout('Je bent niet meer ingelogd. Log opnieuw in bij Synchroniseren.');
    }
    if (r.statusCode == 429) throw const ImportFout('Even rustig aan: probeer het over een paar minuten opnieuw.');
    throw ImportFout(melding ?? 'De server gaf foutcode ${r.statusCode}.');
  }

  static String _alsTekst(http.Response r) {
    final type = r.headers['content-type']?.toLowerCase() ?? '';
    if (type.contains('iso-8859-1') || type.contains('windows-1252')) return latin1.decode(r.bodyBytes);
    return utf8.decode(r.bodyBytes, allowMalformed: true);
  }

  /// Een webpagina als tekst (HTML).
  Future<String> _pagina(Uri url) async {
    if (kIsWeb) {
      if (sync.sleutel == null) {
        throw const ImportFout(
          'In de webapp kun je van websites importeren als je bent ingelogd bij Synchroniseren. Tekst plakken kan altijd.',
        );
      }
      final r = await _http
          .get(_serverAdres('/api/recepten/ophalen', {'url': '$url'}), headers: _serverKoppen)
          .timeout(const Duration(seconds: 40));
      if (r.statusCode == 502 && RegExp(r'foutcode (401|403|429)\b').hasMatch(utf8.decode(r.bodyBytes))) {
        throw SiteWeigert('$url');
      }
      if (r.statusCode != 200) _serverFout(r);
      return _alsTekst(r);
    }
    http.Response? r;
    try {
      r = await _http
          .get(
            url,
            headers: {'User-Agent': _browser, 'Accept-Language': 'nl-NL,nl;q=0.9,en;q=0.7', 'Accept': 'text/html,*/*'},
          )
          .timeout(const Duration(seconds: 25));
    } catch (_) {}
    if (r != null && r.statusCode == 200) return _alsTekst(r);
    // Geweigerd (vaak beveiliging tegen robots): via de ingebouwde browser proberen.
    final viaBrowser = await paginaViaBrowser?.call(url);
    if (viaBrowser != null && viaBrowser.length > 500) return viaBrowser;
    if (r == null) throw const ImportFout('De website reageert niet. Controleer je internetverbinding.');
    if (r.statusCode == 404) throw const ImportFout('Deze pagina bestaat niet (meer).');
    if (const [401, 403, 429].contains(r.statusCode)) throw SiteWeigert('$url');
    throw ImportFout('De website weigert het ophalen (foutcode ${r.statusCode}).');
  }

  /// Een afbeelding, verkleind tot hoogstens 1600 pixels breed. Null als het niet lukt.
  Future<Uint8List?> _afbeelding(String? adres) async {
    final url = adres == null ? null : Uri.tryParse(adres);
    if (url == null || !url.hasScheme) return null;
    try {
      final r = kIsWeb
          ? await _http.get(_serverAdres('/api/recepten/ophalen', {'url': '$url'}), headers: _serverKoppen)
          : await _http.get(url, headers: {'User-Agent': _browser}).timeout(const Duration(seconds: 25));
      if (r.statusCode != 200 || r.bodyBytes.length < 2000 || r.bodyBytes.length > 15 * 1024 * 1024) return null;
      return await compute(_verklein, r.bodyBytes);
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, Object?>> _json(Uri url) async {
    final r = await _http.get(url, headers: {'User-Agent': _browser}).timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw ImportFout('Foutcode ${r.statusCode}');
    return Map<String, Object?>.from(jsonDecode(utf8.decode(r.bodyBytes)) as Map);
  }

  // -------------------------------------------------------------------------
  // Links
  // -------------------------------------------------------------------------

  /// Importeert van een link; [invoer] mag ook tekst met een link erin zijn.
  Future<ImportResultaat> vanLink(String invoer, {void Function(String)? voortgang}) async {
    final url = eersteLink(invoer) ?? Uri.tryParse('https://${invoer.trim()}');
    if (url == null || !url.host.contains('.')) throw const ImportFout('Dit is geen geldige link.');
    final platform = platformVan(url);
    if (platform == null) {
      voortgang?.call('Pagina ophalen…');
      final concept = uitHtml(await _pagina(url), bron: '$url');
      if (concept == null) throw const ImportFout('Op deze pagina kon ik geen recept vinden.');
      voortgang?.call('Foto ophalen…');
      return ImportResultaat(concept, foto: await _afbeelding(concept.fotoUrl));
    }
    return _vanSocial(url, platform, voortgang);
  }

  Future<ImportResultaat> _vanSocial(Uri url, Platform platform, void Function(String)? voortgang) async {
    var titel = '', beschrijving = '', spraak = '';
    String? thumbnail;
    String? serverMelding;
    if (sync.sleutel != null) {
      voortgang?.call('De video wordt bekeken. Als er gesproken wordt, kan uitschrijven een minuut duren…');
      try {
        final r = await _http
            .post(
              _serverAdres('/api/recepten/video'),
              headers: {..._serverKoppen, 'Content-Type': 'application/json'},
              body: jsonEncode({'url': '$url'}),
            )
            .timeout(const Duration(minutes: 6));
        if (r.statusCode != 200) _serverFout(r);
        final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
        titel = j['titel'] as String? ?? '';
        beschrijving = j['beschrijving'] as String? ?? '';
        spraak = j['spraak'] as String? ?? '';
        thumbnail = j['thumbnail'] as String?;
      } on ImportFout catch (e) {
        serverMelding = e.melding;
      } catch (_) {
        serverMelding = 'De server reageerde niet op tijd.';
      }
    }
    if (titel.isEmpty && beschrijving.isEmpty) {
      if (kIsWeb) {
        throw ImportFout(
          serverMelding ?? 'In de webapp kun je van social media importeren als je bent ingelogd bij Synchroniseren.',
        );
      }
      voortgang?.call('Bijschrift ophalen…');
      final g = await _socialZonderServer(url, platform);
      if (g == null) throw ImportFout(serverMelding ?? 'Deze post kon ik niet openen. Is hij openbaar?');
      (titel, beschrijving, thumbnail) = g;
    }
    var concept = uitSocial(titel: titel, beschrijving: beschrijving, spraak: spraak, fotoUrl: thumbnail, bron: '$url');

    // Staat het volledige recept op een website ("Bekijk het recept hier: ...")?
    if (concept.ingredienten.length < 3) {
      for (final link in RegExp(
        r'''https?://[^\s<>"']+''',
      ).allMatches(beschrijving).map((m) => Uri.tryParse(m.group(0)!))) {
        if (link == null || platformVan(link) != null) continue;
        try {
          voortgang?.call('Recept ophalen van ${link.host}…');
          final web = uitHtml(await _pagina(link), bron: '$link');
          if (web != null && web.ingredienten.isNotEmpty) {
            web.fotoUrl ??= thumbnail;
            concept = web;
            break;
          }
        } catch (_) {}
      }
    }
    voortgang?.call('Foto ophalen…');
    final foto = await _afbeelding(concept.fotoUrl ?? thumbnail);
    String? melding;
    if (concept.ingredienten.isEmpty && concept.stappen.isEmpty) {
      melding = 'In deze post staat geen recept dat ik kon herkennen. Vul het zelf aan.';
    } else if (spraak.isNotEmpty && concept.stappen.isNotEmpty && beschrijving.length < 80) {
      melding = 'De bereiding komt uit wat er in de video gezegd wordt. Loop het even na.';
    }
    if (concept.naam.isEmpty) concept.naam = 'Recept van ${_platformNaam(platform)}';
    return ImportResultaat(concept, foto: foto, melding: melding ?? serverMelding);
  }

  /// Bijschrift en thumbnail zonder eigen server (alleen Android).
  Future<(String, String, String?)?> _socialZonderServer(Uri url, Platform platform) async {
    try {
      switch (platform) {
        case Platform.tiktok:
          // Het bijschrift en de voorbeeldfoto staan als JSON in de pagina.
          final html = await _pagina(url);
          String? veld(String naam) {
            for (final m in RegExp('"$naam":"((?:[^"\\\\]|\\\\.)*)"').allMatches(html)) {
              final waarde = jsonDecode('"${m.group(1)}"') as String;
              if (waarde.trim().isNotEmpty) return waarde;
            }
            return null;
          }
          final beschrijving = veld('desc') ?? metaGegevens(html)['og:description'] ?? '';
          if (beschrijving.isEmpty) return null;
          return (beschrijving, beschrijving, veld('cover') ?? metaGegevens(html)['og:image']);
        case Platform.youtube:
          final j = await _json(Uri.https('www.youtube.com', '/oembed', {'url': '$url', 'format': 'json'}));
          var beschrijving = '';
          try {
            final html = await _pagina(url);
            final m = RegExp(r'"shortDescription":"((?:[^"\\]|\\.)*)"').firstMatch(html);
            if (m != null) beschrijving = jsonDecode('"${m.group(1)}"') as String;
          } catch (_) {}
          return (j['title'] as String? ?? '', beschrijving, j['thumbnail_url'] as String?);
        case Platform.instagram:
        case Platform.facebook:
        case Platform.pinterest:
          final html = await _pagina(url);
          final m = metaGegevens(html);
          final beschrijving = m['og:description'] ?? m['description'] ?? '';
          final titel = m['og:title'] ?? m['title'] ?? '';
          if (beschrijving.isEmpty && titel.isEmpty) return null;
          return (titel, beschrijving, m['og:image']);
      }
    } catch (_) {
      return null;
    }
  }

  static String _platformNaam(Platform p) => switch (p) {
    Platform.tiktok => 'TikTok',
    Platform.instagram => 'Instagram',
    Platform.facebook => 'Facebook',
    Platform.youtube => 'YouTube',
    Platform.pinterest => 'Pinterest',
  };

  // -------------------------------------------------------------------------
  // Tekst, foto, PDF
  // -------------------------------------------------------------------------

  /// Geplakte tekst. [bron]: de link waar de tekst vandaan komt (als een site de app weigerde).
  ImportResultaat vanTekst(String tekst, {String bron = ''}) {
    final concept = uitTekst(tekst);
    if (bron.isNotEmpty) concept.bron = bron;
    if (concept.leeg) throw const ImportFout('In deze tekst kon ik geen ingrediënten of stappen vinden.');
    return ImportResultaat(concept, melding: concept.naam.isEmpty ? 'Geef het recept nog een naam.' : null);
  }

  /// Leest een foto of PDF via de eigen server (webapp), met de tekstherkenning van Windows.
  Future<List<List<OcrRegel>>> _leesViaServer(Future<Uint8List> Function()? lees, String naam) async {
    if (sync.sleutel == null || lees == null) throw const ImportFout(inloggenVoorFotos);
    final verzoek = http.MultipartRequest('POST', _serverAdres('/api/recepten/foto'))
      ..headers.addAll(_serverKoppen)
      ..files.add(http.MultipartFile.fromBytes('bestand', await lees(), filename: naam));
    final http.Response r;
    try {
      r = await http.Response.fromStream(await _http.send(verzoek)).timeout(const Duration(minutes: 2));
    } catch (_) {
      throw const ImportFout('De server reageerde niet. Probeer het later nog eens.');
    }
    if (r.statusCode != 200) _serverFout(r);
    return regelsVanServer(jsonDecode(utf8.decode(r.bodyBytes)) as Map);
  }

  /// Vertaalt Engelse zinnen naar het Nederlands via de eigen server (DeepL).
  Future<List<String>> vertaalViaServer(List<String> zinnen) async {
    final r = await _http
        .post(
          _serverAdres('/api/recepten/vertalen'),
          headers: {..._serverKoppen, 'Content-Type': 'application/json'},
          body: jsonEncode({'zinnen': zinnen}),
        )
        .timeout(const Duration(minutes: 1));
    if (r.statusCode != 200) _serverFout(r);
    final vertaald = ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['zinnen'] as List).cast<String>();
    if (vertaald.length != zinnen.length) throw const ImportFout('De vertaling kwam niet goed terug.');
    return vertaald;
  }

  /// Een foto van een recept (kookboek, tijdschrift, handgeschreven). Op Android leest het
  /// toestel zelf de tekst; in de webapp doet de eigen server dat, met de bytes uit [lees].
  Future<ImportResultaat> vanFoto(String pad, {Future<Uint8List> Function()? lees, String naam = 'foto.jpg'}) async {
    final concept = uitFoto(kanFotosLezen ? [await regelsUitFoto(pad)] : await _leesViaServer(lees, naam));
    if (concept.leeg) {
      throw const ImportFout('Op deze foto kon ik geen recept lezen. Is de tekst scherp en goed belicht?');
    }
    return ImportResultaat(concept, melding: 'Gelezen van een foto: controleer vooral de hoeveelheden.');
  }

  /// Een PDF: de pagina's worden plaatjes en de tekstherkenning leest ze (op Android het
  /// toestel, in de webapp de eigen server).
  /// Zo werkt het voor gewone PDF's en voor scans.
  Future<ImportResultaat> vanPdf(
    String pad, {
    void Function(String)? voortgang,
    Future<Uint8List> Function()? lees,
    String naam = 'recept.pdf',
  }) async {
    voortgang?.call('PDF lezen…');
    final paginas = <List<OcrRegel>>[];
    if (kanFotosLezen) {
      for (final pagina in await pdfPaginas(pad, max: 4)) {
        paginas.add(await regelsUitFoto(pagina));
      }
    } else {
      paginas.addAll(await _leesViaServer(lees, naam));
    }
    final concept = uitFoto(paginas);
    if (concept.leeg) throw const ImportFout('In deze PDF kon ik geen recept vinden.');
    // Geen foto uit de PDF: na het bewaren zoekt de app zelf een passende foto.
    return ImportResultaat(concept, melding: 'Gelezen uit een PDF: controleer vooral de hoeveelheden.');
  }
}

/// Verkleint een foto tot hoogstens 1600 pixels breed en maakt er een JPEG van.
Uint8List? _verklein(Uint8List bytes) {
  final beeld = img.decodeImage(bytes);
  if (beeld == null) return null;
  final klein = beeld.width > 1600 ? img.copyResize(beeld, width: 1600) : beeld;
  return Uint8List.fromList(img.encodeJpg(klein, quality: 85));
}
