// Test tegen een echte (lokale) PocketBase met de serverbestanden uit server/.
// Draait alleen als RECEPTEN_TESTSERVER is gezet, bijvoorbeeld:
//   RECEPTEN_TESTSERVER=http://127.0.0.1:8099 RECEPTEN_TESTSU=test@voorbeeld.nl:testwachtwoord123 flutter test test/sync_server_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pocketbase/pocketbase.dart';
import 'package:receptenapp/data/sync.dart';
import 'package:sembast/sembast_memory.dart';

final _server = Platform.environment['RECEPTEN_TESTSERVER'];
final _su = Platform.environment['RECEPTEN_TESTSU'] ?? '';
var _teller = 0;

// Een echt (piepklein) PNG-plaatje.
const _png = 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

final _recepten = stringMapStoreFactory.store('recepten');
final _fotos = StoreRef<String, String>('fotos');
final _planner = StoreRef<String, List<Object?>>('planner');

/// De server staat maar 2 inlogpogingen per 3 seconden toe.
Future<void> _rust() => Future<void>.delayed(const Duration(milliseconds: 3200));

Future<String> _uitnodiging() async {
  final pb = PocketBase(_server!);
  final [mail, ww] = _su.split(':');
  await pb.collection('_superusers').authWithPassword(mail, ww);
  final r = await pb.collection('uitnodigingen').create(body: {'beheerder': true});
  return r.getStringValue('code');
}

class _Apparaat {
  _Apparaat._(this.db, this.sync);
  final Database db;
  final SyncDienst sync;
  var ververst = 0;

  static Future<_Apparaat> nieuw() async {
    final db = await newDatabaseFactoryMemory().openDatabase('sync-${_teller++}.db');
    late _Apparaat a;
    final sync = SyncDienst(db, naOntvangen: () async => a.ververst++);
    a = _Apparaat._(db, sync);
    await sync.start();
    return a;
  }
}

void main() {
  final overslaan = _server == null ? 'RECEPTEN_TESTSERVER niet gezet' : null;
  final email = 'test${DateTime.now().millisecondsSinceEpoch}@voorbeeld.nl';
  const ww = 'geheim-wachtwoord-1';

  test(
    'twee apparaten blijven gelijk',
    () async {
      final a = await _Apparaat.nieuw();
      await _recepten.record('r1').put(a.db, {'naam': 'Pasta', 'gewijzigd': DateTime(2026).toIso8601String()});
      await _fotos.record('r1').put(a.db, _png);
      await _rust();
      await a.sync.accountMaken(adres: _server!, code: await _uitnodiging(), email: email, wachtwoord: ww);
      expect(a.sync.verbonden, isTrue);
      expect(a.sync.beheerder, isTrue);
      await a.sync.synchroniseer();
      expect(a.sync.laatsteFout, isNull);
      expect(await a.sync.wachtend(), 0);

      // Tweede apparaat met een eigen (voorbeeld)recept: samenvoegen.
      final b = await _Apparaat.nieuw();
      await _recepten.record('vb').put(b.db, {'naam': 'Voorbeeld'});
      await _rust();
      await b.sync.inloggen(adres: _server!, email: email, wachtwoord: ww);
      await b.sync.synchroniseer();
      expect(b.sync.laatsteFout, isNull);
      expect((await _recepten.record('r1').get(b.db))?['naam'], 'Pasta');
      expect((await _fotos.record('r1').get(b.db))?.length, (await _fotos.record('r1').get(a.db))!.length);
      expect(b.ververst, greaterThan(0));

      // A krijgt het recept van B.
      await a.sync.synchroniseer();
      expect((await _recepten.record('vb').get(a.db))?['naam'], 'Voorbeeld');

      // Wijzigen op B, verwijderen op B, plannen op B → zichtbaar op A.
      await _recepten.record('r1').put(b.db, {'naam': 'Pasta puttanesca'});
      await _recepten.record('vb').delete(b.db);
      await _planner.record('2026-12-14').put(b.db, ['r1']);
      await b.sync.synchroniseer();
      await a.sync.synchroniseer();
      expect((await _recepten.record('r1').get(a.db))?['naam'], 'Pasta puttanesca');
      expect(await _recepten.record('vb').get(a.db), isNull);
      expect(await _planner.record('2026-12-14').get(a.db), ['r1']);
      expect(await a.sync.wachtend(), 0, reason: 'ontvangen wijzigingen gaan niet terug de wachtrij in');

      // Botsing: allebei wijzigen zonder tussendoor te synchroniseren; de laatste wint.
      await _recepten.record('r1').put(a.db, {'naam': 'Versie A'});
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await _recepten.record('r1').put(b.db, {'naam': 'Versie B'});
      await a.sync.synchroniseer();
      await b.sync.synchroniseer();
      await a.sync.synchroniseer();
      expect((await _recepten.record('r1').get(a.db))?['naam'], 'Versie B');
      expect((await _recepten.record('r1').get(b.db))?['naam'], 'Versie B');

      // Nieuw apparaat dat 'vervangen' kiest: alleen wat in het account staat.
      final c = await _Apparaat.nieuw();
      await _recepten.record('weg').put(c.db, {'naam': 'Weg ermee'});
      await _rust();
      await c.sync.inloggen(adres: _server!, email: email, wachtwoord: ww, samenvoegen: false);
      await c.sync.synchroniseer();
      expect(await _recepten.record('weg').get(c.db), isNull);
      expect((await _recepten.record('r1').get(c.db))?['naam'], 'Versie B');

      // Uitnodiging maken als beheerder.
      final u = await a.sync.maakUitnodiging();
      expect(u.server, _server);
      expect(u.code, matches(RegExp(r'^[2-9A-HJKMNP-Z]{8}$')));

      // Met de korte code, in kleine letters en met streepje, een account maken.
      final e = await _Apparaat.nieuw();
      await _rust();
      await e.sync.accountMaken(adres: _server!, code: u.leesbaar.toLowerCase(), email: 'kort$email', wachtwoord: ww);
      expect(e.sync.verbonden, isTrue);
      expect(e.sync.beheerder, isFalse);

      // Uitloggen: recepten blijven staan.
      await c.sync.uitloggen();
      expect(c.sync.verbonden, isFalse);
      expect((await _recepten.record('r1').get(c.db))?['naam'], 'Versie B');
    },
    skip: overslaan,
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test(
    'wachtwoord wijzigen: dit apparaat blijft ingelogd, het andere niet',
    () async {
      const nieuw = 'ander-wachtwoord-2';
      final a = await _Apparaat.nieuw();
      final b = await _Apparaat.nieuw();
      for (final x in [a, b]) {
        await _rust();
        await x.sync.inloggen(adres: _server!, email: email, wachtwoord: ww);
        await x.sync.synchroniseer();
      }
      Object? fout;
      try {
        await a.sync.wijzigWachtwoord(oud: 'klopt-niet-123', nieuw: nieuw);
      } catch (e) {
        fout = e;
      }
      expect(foutTekst(fout!), 'Je huidige wachtwoord klopt niet.');
      await _rust();
      await a.sync.wijzigWachtwoord(oud: ww, nieuw: nieuw);
      await a.sync.synchroniseer();
      expect(a.sync.verbonden, isTrue);
      expect(a.sync.laatsteFout, isNull);
      await b.sync.synchroniseer();
      expect(b.sync.laatsteFout, isNotNull);
      expect(b.sync.verbonden, isFalse);
      // Weer terug, voor de andere tests.
      await _rust();
      await a.sync.wijzigWachtwoord(oud: nieuw, nieuw: ww);
    },
    skip: overslaan,
    timeout: const Timeout(Duration(minutes: 2)),
  );

  // Vraagt ook een (nep)mailserver die de laatste mail in dit bestand zet.
  final mailbestand = Platform.environment['RECEPTEN_TESTMAIL'];
  test(
    'wachtwoord vergeten: mail, link en nieuw wachtwoord',
    () async {
      const nieuw = 'hersteld-wachtwoord-3';
      final mail = 'herstel$email';
      final a = await _Apparaat.nieuw();
      await _rust();
      await a.sync.accountMaken(adres: _server!, code: await _uitnodiging(), email: mail, wachtwoord: ww);
      final b = await _Apparaat.nieuw();
      // Een onbekend adres geeft geen fout (en verklapt dus niets).
      await b.sync.vraagHerstel(adres: _server!, email: 'onbekend$email');
      await b.sync.vraagHerstel(adres: _server!, email: mail);
      final bestand = File(mailbestand!);
      for (var i = 0; i < 40 && !(await bestand.exists() && (await bestand.readAsString()).contains(mail)); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
      final tekst = await bestand.readAsString();
      expect(tekst, contains('Nieuw wachtwoord kiezen'));
      final url = RegExp(r'https://ajd1685[^"\s]*herstel=[\w.-]+').firstMatch(tekst)!.group(0)!;
      final link = HerstelLink.uitLink(url.replaceAll('&amp;', '&'), standaardServer: 'https://x')!;
      expect(link.email, mail);
      final hier = HerstelLink(server: _server!, sleutel: link.sleutel, email: link.email);
      await b.sync.herstelWachtwoord(hier, nieuw: nieuw);
      Object? fout;
      try {
        await b.sync.herstelWachtwoord(hier, nieuw: 'nog-een-keer-4');
      } catch (e) {
        fout = e;
      }
      expect(foutTekst(fout!), startsWith('Deze link is verlopen of al gebruikt.'));
      await _rust();
      await b.sync.inloggen(adres: _server!, email: mail, wachtwoord: nieuw);
      expect(b.sync.verbonden, isTrue);
    },
    skip: overslaan ?? (mailbestand == null ? 'RECEPTEN_TESTMAIL niet gezet' : null),
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('foutmeldingen in het Nederlands', () async {
    final d = await _Apparaat.nieuw();
    Object? fout;
    try {
      await _rust();
      await d.sync.inloggen(adres: _server!, email: email, wachtwoord: 'fout-wachtwoord');
    } catch (e) {
      fout = e;
    }
    expect(foutTekst(fout!), 'E-mailadres of wachtwoord klopt niet.');
    try {
      await _rust();
      await d.sync.accountMaken(adres: _server!, code: 'nep', email: 'x$email', wachtwoord: ww);
    } catch (e) {
      fout = e;
    }
    expect(foutTekst(fout), 'Deze uitnodiging bestaat niet.');
  }, skip: overslaan);
}
