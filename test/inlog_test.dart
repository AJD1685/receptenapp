import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:receptenapp/data/sync.dart';
import 'package:sembast/sembast_memory.dart';

/// Een inlogsleutel zoals de server die geeft, [geldig] vanaf nu.
String _token(String naam, Duration geldig) {
  String deel(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  final exp = DateTime.now().add(geldig).millisecondsSinceEpoch ~/ 1000;
  return '${deel({'alg': 'HS256'})}.${deel({'exp': exp, 'id': naam})}.x';
}

/// Nepserver: inloggen, vernieuwen en een lege lijst met gegevens.
class _Server {
  var vernieuwd = 0;
  var vernieuwStatus = 200;
  var wachtwoord = 'geheim';

  http.Client client() => MockClient((q) async {
    http.Response json(Object o, [int status = 200]) =>
        http.Response(jsonEncode(o), status, headers: {'content-type': 'application/json'});
    final pad = q.url.path;
    const gebruiker = {'id': 'u1', 'collectionName': 'users', 'email': 'test@voorbeeld.nl'};
    if (q.method == 'PATCH' && pad.endsWith('/users/records/u1')) {
      final b = jsonDecode(q.body) as Map;
      if (b['oldPassword'] != wachtwoord) {
        return json({
          'message': 'Failed to update record.',
          'data': {
            'oldPassword': {'code': 'x', 'message': 'Missing or invalid old password.'},
          },
        }, 400);
      }
      wachtwoord = b['password'] as String;
      return json(gebruiker);
    }
    if (pad.endsWith('/auth-with-password')) {
      if ((jsonDecode(q.body) as Map)['password'] != wachtwoord) {
        return json({'message': 'Failed to authenticate.', 'data': <String, Object>{}}, 400);
      }
      return json({'token': _token('eerste', const Duration(days: 7)), 'record': gebruiker});
    }
    if (pad.endsWith('/auth-refresh')) {
      vernieuwd++;
      if (vernieuwStatus != 200) return json({'message': 'fout'}, vernieuwStatus);
      return json({'token': _token('vernieuwd$vernieuwd', const Duration(days: 7)), 'record': gebruiker});
    }
    if (pad.endsWith('/gegevens/records')) {
      return json({'page': 1, 'perPage': 200, 'totalItems': 0, 'totalPages': 0, 'items': <Object>[]});
    }
    return json({'message': 'niet gevonden'}, 404);
  });
}

final _instellingen = StoreRef<String, Object?>('instellingen');
var _teller = 0;

void main() {
  late Database db;
  late _Server server;
  late List<SyncDienst> diensten;

  setUp(() async {
    db = await newDatabaseFactoryMemory().openDatabase('inlog-${_teller++}.db');
    server = _Server();
    diensten = [];
  });
  tearDown(() async {
    for (final d in diensten) {
      await d.synchroniseer(); // wat nog loopt eerst afmaken
      d.dispose();
    }
  });

  /// De app (opnieuw) starten met dezelfde gegevens.
  Future<SyncDienst> start() async {
    final s = SyncDienst(db, naOntvangen: () async {}, httpClient: server.client);
    diensten.add(s);
    await s.start();
    return s;
  }

  Future<void> inloggen(SyncDienst s, {bool samenvoegen = true}) => s.inloggen(
    adres: 'https://recepten.test',
    email: 'test@voorbeeld.nl',
    wachtwoord: 'geheim',
    samenvoegen: samenvoegen,
  );

  Future<void> klaar(SyncDienst s) async {
    await s.synchroniseer();
    await pumpEventQueue();
  }

  for (final samenvoegen in [true, false]) {
    test('na inloggen en opnieuw starten nog ingelogd (samenvoegen: $samenvoegen)', () async {
      final a = await start();
      await inloggen(a, samenvoegen: samenvoegen);
      await klaar(a);
      expect(a.verbonden, isTrue);
      final b = await start();
      expect(b.verbonden, isTrue);
      expect(b.email, 'test@voorbeeld.nl');
    });
  }

  /// Doet alsof de inlog twee dagen geleden voor het laatst vernieuwd is.
  Future<void> maakOud() async {
    final m = Map<String, Object?>.from(await _instellingen.record('sync').get(db) as Map);
    m['vernieuwd'] = DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
    await _instellingen.record('sync').put(db, m);
  }

  test('de inlog wordt na een dag vernieuwd en bewaard', () async {
    final a = await start();
    await inloggen(a);
    await klaar(a);
    final eerste = server.vernieuwd;
    await klaar(a);
    expect(server.vernieuwd, eerste, reason: 'niet bij elke keer synchroniseren');

    await maakOud();
    final b = await start();
    await klaar(b);
    expect(server.vernieuwd, eerste + 1);
    final c = await start();
    expect(c.sleutel, b.sleutel);
  });

  test('vernieuwen mislukt door een storing: ingelogd blijven', () async {
    final a = await start();
    await inloggen(a);
    await klaar(a);
    await maakOud();
    server.vernieuwStatus = 500;
    await klaar(a);
    expect(server.vernieuwd, 1);
    expect(a.verbonden, isTrue);
    expect(a.laatsteFout, isNull);
  });

  test('wachtwoord wijzigen: daarna nog ingelogd', () async {
    final a = await start();
    await inloggen(a);
    await klaar(a);
    Object? fout;
    try {
      await a.wijzigWachtwoord(oud: 'verkeerd', nieuw: 'nieuw-geheim');
    } catch (e) {
      fout = e;
    }
    expect(foutTekst(fout!), 'Je huidige wachtwoord klopt niet.');
    expect(a.verbonden, isTrue);
    await a.wijzigWachtwoord(oud: 'geheim', nieuw: 'nieuw-geheim');
    await klaar(a);
    expect(server.wachtwoord, 'nieuw-geheim');
    expect(a.verbonden, isTrue);
    expect(a.laatsteFout, isNull);
  });

  test('sleutel ingetrokken door de server: uitgelogd', () async {
    final a = await start();
    await inloggen(a);
    await klaar(a);
    await maakOud();
    server.vernieuwStatus = 401;
    await klaar(a);
    expect(a.verbonden, isFalse);
  });
}
