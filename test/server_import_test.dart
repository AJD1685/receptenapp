// Foto's lezen en vertalen via de eigen server (de webapp, bijv. op een iPhone).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:receptenapp/data/importeren.dart';
import 'package:receptenapp/data/importeur.dart';

import 'dart:math';

import 'package:receptenapp/data/sync.dart';
import 'package:sembast/sembast_memory.dart';

String _token() {
  String deel(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(days: 7)).millisecondsSinceEpoch ~/ 1000;
  return '${deel({'alg': 'HS256'})}.${deel({'exp': exp, 'id': 'u1'})}.x';
}

/// Een regel zoals foto.ps1 hem geeft: hoekpunten en woorden als [tekst, x, y, breedte, hoogte].
Map<String, Object> _regel(String tekst, double x, double y) {
  final woorden = <List<Object>>[];
  var links = x;
  for (final w in tekst.split(' ')) {
    woorden.add([w, links, y, w.length * 10.0, 20.0]);
    links += w.length * 10.0 + 8;
  }
  final rechts = links - 8;
  return {
    't': tekst,
    'h': [x, y, rechts, y, rechts, y + 20, x, y + 20],
    'w': woorden,
  };
}

final _pagina = [
  _regel('Pannenkoeken', 40, 20),
  _regel('Ingrediënten', 40, 80),
  _regel('250 g bloem', 40, 110),
  _regel('2 eieren', 40, 140),
  _regel('500 ml melk', 40, 170),
  _regel('Bereiding', 40, 230),
  _regel('Klop de eieren met de melk en de bloem tot een glad beslag.', 40, 260),
  _regel('Bak de pannenkoeken in een hete pan met wat boter.', 40, 290),
];

void main() {
  late List<http.Request> verzoeken;
  late Importeur importeur;
  SyncDienst? sync;

  Future<void> start({required bool ingelogd, Object? fotoAntwoord, int fotoStatus = 200}) async {
    verzoeken = [];
    final client = MockClient((q) async {
      verzoeken.add(q);
      http.Response json(Object o, [int status = 200]) =>
          http.Response(jsonEncode(o), status, headers: {'content-type': 'application/json; charset=utf-8'});
      final pad = q.url.path;
      if (q.url.host == 'weigert.example') return http.Response('Toegang geweigerd', 403);
      if (pad.endsWith('/auth-with-password')) {
        return json({
          'token': _token(),
          'record': {'id': 'u1', 'collectionName': 'users', 'email': 't@voorbeeld.nl'},
        });
      }
      if (pad.endsWith('/auth-refresh')) return json({'message': 'nee'}, 500);
      if (pad.endsWith('/gegevens/records')) {
        return json({'page': 1, 'perPage': 200, 'totalItems': 0, 'totalPages': 0, 'items': <Object>[]});
      }
      if (pad == '/api/recepten/foto') return json(fotoAntwoord ?? {'paginas': <Object>[]}, fotoStatus);
      if (pad == '/api/recepten/vertalen') {
        final zinnen = (jsonDecode(q.body) as Map)['zinnen'] as List;
        return json({
          'zinnen': [for (final z in zinnen) 'NL:$z'],
        });
      }
      return json({'message': 'onbekend'}, 404);
    });
    final db = await newDatabaseFactoryMemory().openDatabase(
      'server-import-${DateTime.now().microsecondsSinceEpoch}.db',
    );
    final s = SyncDienst(db, naOntvangen: () async {}, httpClient: () => client);
    sync = s;
    await s.start();
    if (ingelogd) {
      await s.inloggen(adres: 'https://recepten.test', email: 't@voorbeeld.nl', wachtwoord: 'geheim');
      await s.synchroniseer();
    }
    importeur = Importeur(s, client: client);
  }

  tearDown(() {
    sync?.dispose();
    sync = null;
  });

  test('antwoord van de server wordt regels met hoekpunten en woorden', () {
    final p = regelsVanServer({
      'paginas': [
        [_regel('2 eieren', 10, 20)],
        <Object>[],
      ],
    });
    expect(p, hasLength(2));
    final r = p.first.single;
    expect(r.geheel.tekst, '2 eieren');
    expect(r.geheel.hoeken.first, const Point(10.0, 20.0));
    expect(r.woorden.map((w) => w.tekst), ['2', 'eieren']);
    expect(r.woorden.last.hoeken[2], const Point(88.0, 40.0));
  });

  test('los gelezen stapnummer komt weer voor zijn regel', () {
    final r = regelsVanServer({
      'paginas': [
        [
          _regel('Bereiding', 40, 20),
          _regel('1', 40, 60),
          _regel('Verwarm de oven voor.', 70, 61),
          _regel('2. Kook.', 40, 100),
        ],
      ],
    }).single;
    expect(r.map((r) => r.geheel.tekst), ['Bereiding', '1. Verwarm de oven voor.', '2. Kook.']);
    expect(r[1].geheel.hoeken.first, const Point(40.0, 60.0));
    expect(r[1].woorden.first.tekst, '1.');
  });

  test('foto lezen via de server', () async {
    await start(
      ingelogd: true,
      fotoAntwoord: {
        'paginas': [_pagina],
      },
    );
    final r = await importeur.vanFoto('blob:x', lees: () async => utf8.encode('plaatje'), naam: 'IMG_1.jpg');
    expect(r.concept.naam, 'Pannenkoeken');
    expect(r.concept.ingredienten.map((i) => i.naam), ['bloem', 'eieren', 'melk']);
    expect(r.concept.stappen, hasLength(2));
    final q = verzoeken.lastWhere((q) => q.url.path == '/api/recepten/foto');
    expect(q.method, 'POST');
    expect(q.headers['Authorization'], startsWith('ey'));
    expect(q.headers['content-type'], startsWith('multipart/form-data'));
    expect(q.body, contains('name="bestand"; filename="IMG_1.jpg"'));
  });

  test('PDF via de server: alle pagina\'s samen', () async {
    await start(
      ingelogd: true,
      fotoAntwoord: {
        'paginas': [_pagina.sublist(0, 6), _pagina.sublist(6)],
      },
    );
    final r = await importeur.vanPdf('', lees: () async => utf8.encode('%PDF-'), naam: 'recept.pdf');
    expect(r.concept.ingredienten, hasLength(3));
    expect(r.concept.stappen, hasLength(2));
  });

  test('niet ingelogd: duidelijke melding', () async {
    await start(ingelogd: false);
    expect(
      () => importeur.vanFoto('x', lees: () async => utf8.encode('plaatje')),
      throwsA(isA<ImportFout>().having((e) => e.melding, 'melding', inloggenVoorFotos)),
    );
  });

  test('melding van de server komt door', () async {
    await start(
      ingelogd: true,
      fotoAntwoord: {'message': 'Deze afbeelding kon de server niet lezen.'},
      fotoStatus: 422,
    );
    expect(
      () => importeur.vanFoto('x', lees: () async => utf8.encode('plaatje')),
      throwsA(isA<ImportFout>().having((e) => e.melding, 'melding', 'Deze afbeelding kon de server niet lezen.')),
    );
  });

  test('site die de app weigert: link gaat mee voor Bron', () async {
    await start(ingelogd: true);
    expect(
      () => importeur.vanLink('https://weigert.example/recept/'),
      throwsA(isA<SiteWeigert>().having((e) => e.link, 'link', 'https://weigert.example/recept/')),
    );
    final r = importeur.vanTekst(
      'Ingrediënten\n2 eieren\n\nBereiding\nBak de eieren.',
      bron: 'https://weigert.example/recept/',
    );
    expect(r.concept.bron, 'https://weigert.example/recept/');
  });

  test('vertalen via de server', () async {
    await start(ingelogd: true);
    expect(await importeur.vertaalViaServer(['Serve hot.', 'Enjoy!']), ['NL:Serve hot.', 'NL:Enjoy!']);
  });

  // Echte foto's, gelezen door de tekstherkenning van Windows (niet in git: auteursrecht).
  Object? zonder(String naam) => File('test/voorbeelden/$naam').existsSync() ? null : 'voorbeeld $naam ontbreekt';
  Concept uitBestand(String naam) =>
      uitFoto(regelsVanServer(jsonDecode(File('test/voorbeelden/$naam').readAsStringSync()) as Map));

  test('echte foto via Windows: kookgids', skip: zonder('server_appelmoes.json'), () {
    final c = uitBestand('server_appelmoes.json');
    expect(c.naam, startsWith('Zelfgemaakte appelmoes'));
    expect(c.ingredienten.map((i) => i.naam), ['appels', 'water', 'kaneelsuiker (of meer)']);
    expect(c.stappen, hasLength(3));
  });

  test('echte foto via Windows: kookboek met twee kolommen', skip: zonder('server_gehakt.json'), () {
    final c = uitBestand('server_gehakt.json');
    expect((c.tijdSnijden, c.tijdKoken), (15, 300));
    // De sierlijke titel leest Windows slecht; de rest goed. (Tomatenstukjes staan op twee regels.)
    expect(c.ingredienten, hasLength(13));
    expect(c.ingredienten.first.hoeveelheid, 800);
    expect(c.ingredienten.last.naam, 'beetje (kruiden)paneermeel');
    expect(c.stappen, hasLength(13));
    expect(c.stappen.last, startsWith('Saus eventueel'));
  });
}
