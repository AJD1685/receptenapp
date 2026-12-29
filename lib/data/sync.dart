/// Synchroniseren met de eigen Recepten-server (PocketBase).
///
/// Werkwijze:
/// - Elke wijziging in de gesynchroniseerde stores komt in een wachtrij
///   (store 'syncwachtrij': "soort|sleutel" → tijdstip van de wijziging).
/// - Synchroniseren = eerst ophalen wat er op de server veranderd is, dan de
///   wachtrij versturen. Bij een botsing wint de nieuwste wijziging.
/// - De app blijft zonder internet gewoon werken; de wachtrij wacht dan.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart' show ChangeNotifier;
import 'package:pocketbase/pocketbase.dart';
import 'package:sembast/sembast.dart';

/// De stores die meegaan naar de server. ('instellingen' blijft per apparaat.)
const syncSoorten = ['recepten', 'categorieen', 'planner', 'fotos', 'fotobronnen'];

final _wachtrij = StoreRef<String, int>('syncwachtrij');
final _serverIds = StoreRef<String, String>('syncids');
final _instellingen = StoreRef<String, Object?>('instellingen');
StoreRef<String, Object?> _store(String soort) => StoreRef<String, Object?>(soort);

String _sleutel(String soort, String sleutel) => '$soort|$sleutel';

/// Een uitnodiging: voor welke server en met welke code.
class Uitnodiging {
  const Uitnodiging({required this.server, required this.code});
  final String server;
  final String code;

  /// Leest een link als `https://…/receptenapp/?uitnodiging=K7P4Q9XM`
  /// (eventueel met `&server=https://x.duckdns.org`).
  static Uitnodiging? uitLink(String tekst, {required String standaardServer}) {
    final uri = Uri.tryParse(tekst.trim());
    final code = uri?.queryParameters['uitnodiging'];
    if (code == null || code.isEmpty) return null;
    final server = uri!.queryParameters['server'];
    return Uitnodiging(
      server: normaliseerServer(server == null || server.isEmpty ? standaardServer : server),
      code: code,
    );
  }

  /// Leest wat iemand invult: een code ("K7P4-Q9XM") of een hele link.
  static Uitnodiging? uitTekst(String tekst, {required String standaardServer}) {
    final t = tekst.trim();
    if (t.contains('uitnodiging=')) return uitLink(t, standaardServer: standaardServer);
    final code = t.replaceAll(RegExp(r'\s'), '');
    if (code.length < 6 || code.contains('/') || code.contains('.')) return null;
    return Uitnodiging(server: normaliseerServer(standaardServer), code: code);
  }

  /// De code zoals je hem voorleest: "K7P4-Q9XM".
  String get leesbaar => code.length == 8 ? '${code.substring(0, 4)}-${code.substring(4)}' : code;

  String alsLink(String webapp, {required String standaardServer}) => Uri.parse(webapp)
      .replace(
        queryParameters: {
          if (normaliseerServer(server) != normaliseerServer(standaardServer)) 'server': server,
          'uitnodiging': code,
        },
      )
      .toString();
}

/// De link uit de mail bij een vergeten wachtwoord: `…/receptenapp/?server=…&herstel=<sleutel>`.
class HerstelLink {
  const HerstelLink({required this.server, required this.sleutel, this.email = ''});
  final String server;
  final String sleutel;

  /// Het e-mailadres uit de sleutel (alleen om te tonen; de server controleert zelf).
  final String email;

  static HerstelLink? uitLink(String tekst, {required String standaardServer}) {
    final uri = Uri.tryParse(tekst.trim());
    final sleutel = uri?.queryParameters['herstel'];
    if (sleutel == null || sleutel.isEmpty) return null;
    final server = uri!.queryParameters['server'];
    var email = '';
    try {
      final inhoud = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(sleutel.split('.')[1]))));
      if (inhoud case {'email': final String e}) email = e;
    } catch (_) {
      // Geen leesbare sleutel: de server keurt hem straks af.
    }
    return HerstelLink(
      server: normaliseerServer(server == null || server.isEmpty ? standaardServer : server),
      sleutel: sleutel,
      email: email,
    );
  }
}

/// "x.duckdns.org" → "https://x.duckdns.org" (zonder / aan het eind).
String normaliseerServer(String adres) {
  var a = adres.trim();
  if (a.isEmpty) return a;
  if (!a.startsWith('http://') && !a.startsWith('https://')) a = 'https://$a';
  while (a.endsWith('/')) {
    a = a.substring(0, a.length - 1);
  }
  return a;
}

/// Begrijpelijke foutmelding uit een fout van de server.
String foutTekst(Object fout) {
  if (fout is ClientException) {
    if (fout.statusCode == 0) return 'Geen verbinding met de server. Klopt het adres en heb je internet?';
    final bericht = fout.response['message'];
    final velden = fout.response['data'];
    if (velden is Map && velden.isNotEmpty) {
      final eerste = velden.values.first;
      if (eerste is Map && eerste['message'] is String) {
        final m = eerste['message'] as String;
        if (m.contains('unique')) return 'Er bestaat al een account met dit e-mailadres.';
        if (m.contains('at least')) return 'Het wachtwoord moet minstens 8 tekens hebben.';
        if (m.contains('expired token')) {
          return 'Deze link is verlopen of al gebruikt. Vraag een nieuwe herstelmail aan.';
        }
        if (m.contains('old password')) return 'Je huidige wachtwoord klopt niet.';
        if (m.contains('email')) return 'Dat e-mailadres klopt niet.';
        return m;
      }
    }
    if (fout.statusCode == 400 && bericht == 'Failed to authenticate.') return 'E-mailadres of wachtwoord klopt niet.';
    if (fout.statusCode == 429) return 'Te veel pogingen. Wacht even en probeer het opnieuw.';
    if (bericht is String && bericht.isNotEmpty) return bericht;
  }
  return 'Er ging iets mis: $fout';
}

class SyncDienst extends ChangeNotifier {
  SyncDienst(this._db, {required this.naOntvangen, http.Client Function()? httpClient})
    : _httpClient = httpClient; // ignore: prefer_initializing_formals

  final Database _db;

  /// Wordt aangeroepen als er gegevens van de server zijn binnengekomen (scherm verversen).
  final Future<void> Function() naOntvangen;
  final http.Client Function()? _httpClient;

  PocketBase? _pb;
  String? server;
  String? laatsteFout;
  DateTime? laatsteSync;
  bool bezig = false;

  bool _ontvangen = false;
  bool _luistert = false;
  Timer? _verstuurTimer;
  Timer? _periodiek;
  UnsubscribeFunc? _stopRealtime;
  Future<void>? _lopend;
  bool _wisselt = false;
  bool _nogEenKeer = false;

  bool get verbonden => _pb?.authStore.isValid ?? false;
  String get email => _pb?.authStore.record?.getStringValue('email') ?? '';
  bool get beheerder => _pb?.authStore.record?.getBoolValue('beheerder') ?? false;

  /// De inlogsleutel voor eigen verzoeken aan de server (importeren); null als je niet bent ingelogd.
  String? get sleutel => verbonden ? _pb!.authStore.token : null;

  /// Aantal wijzigingen dat nog verstuurd moet worden.
  Future<int> wachtend() => _wachtrij.count(_db);

  // ---------------------------------------------------------------- opstarten

  Future<void> start() async {
    _luisterNaarWijzigingen();
    final opgeslagen = await _instellingen.record('sync').get(_db) as Map?;
    if (opgeslagen == null) return;
    server = opgeslagen['server'] as String?;
    final last = opgeslagen['laatsteSync'] as String?;
    laatsteSync = last == null ? null : DateTime.tryParse(last);
    if (server == null) return;
    _pb = _maakClient(server!, opgeslagen['auth'] as String?);
    if (verbonden) _gaAan();
    notifyListeners();
  }

  PocketBase _maakClient(String adres, String? auth) => PocketBase(
    adres,
    lang: 'nl-NL',
    httpClientFactory: _httpClient,
    authStore: AsyncAuthStore(initial: auth, save: (data) => _bewaarInstelling('auth', data)),
  );

  /// In een transactie, want de inlogsleutel wordt tegelijk met andere instellingen bewaard.
  /// Zonder transactie overschrijft de een de ander, en ben je na opnieuw starten uitgelogd.
  Future<void> _bewaarInstelling(String naam, Object? waarde) => _db.transaction((txn) async {
    final huidig = Map<String, Object?>.from((await _instellingen.record('sync').get(txn) as Map?) ?? {});
    huidig[naam] = waarde;
    await _instellingen.record('sync').put(txn, huidig);
  });

  /// Vernieuwt de inlogsleutel één keer per dag, zodat die niet verloopt zolang je de app gebruikt.
  Future<void> _vernieuwInlog() async {
    final opgeslagen = await _instellingen.record('sync').get(_db) as Map?;
    final vorige = DateTime.tryParse(opgeslagen?['vernieuwd'] as String? ?? '');
    if (vorige != null && DateTime.now().difference(vorige) < const Duration(days: 1)) return;
    try {
      await _pb!.collection('users').authRefresh();
      await _bewaarInstelling('vernieuwd', DateTime.now().toIso8601String());
    } on ClientException catch (e) {
      // Alleen een ingetrokken sleutel telt; bij een storing proberen we het later weer.
      if (e.statusCode == 401) rethrow;
    }
  }

  /// Elke wijziging in een gesynchroniseerde store komt in de wachtrij
  /// (behalve wijzigingen die net van de server kwamen).
  void _luisterNaarWijzigingen() {
    if (_luistert) return;
    _luistert = true;
    for (final soort in syncSoorten) {
      _store(soort).addOnChangesListener(_db, (txn, changes) async {
        if (_ontvangen) return;
        final nu = DateTime.now().millisecondsSinceEpoch;
        for (final c in changes) {
          await _wachtrij.record(_sleutel(soort, c.ref.key)).put(txn, nu);
        }
        _planVersturen();
      });
    }
  }

  void _planVersturen() {
    if (!verbonden) return;
    _verstuurTimer?.cancel();
    _verstuurTimer = Timer(const Duration(seconds: 2), () => unawaited(synchroniseer()));
  }

  void _gaAan() {
    unawaited(synchroniseer());
    _periodiek?.cancel();
    _periodiek = Timer.periodic(const Duration(minutes: 5), (_) => unawaited(synchroniseer()));
    unawaited(_luisterNaarServer());
  }

  Future<void> _luisterNaarServer() async {
    try {
      await _stopRealtime?.call();
      _stopRealtime = await _pb!.collection('gegevens').subscribe('*', (_) {
        _verstuurTimer?.cancel();
        _verstuurTimer = Timer(const Duration(milliseconds: 800), () => unawaited(synchroniseer()));
      });
    } catch (_) {
      // Geen live-verbinding: de periodieke synchronisatie vangt het op.
    }
  }

  // ---------------------------------------------------------------- account

  /// Inloggen. [samenvoegen]: recepten die al op dit apparaat staan gaan mee naar het account;
  /// anders worden ze vervangen door wat in het account staat.
  Future<void> inloggen({
    required String adres,
    required String email,
    required String wachtwoord,
    bool samenvoegen = true,
  }) async {
    final s = normaliseerServer(adres);
    final pb = _maakClient(s, null);
    await pb.collection('users').authWithPassword(email.trim(), wachtwoord);
    await _verbind(pb, s, samenvoegen: samenvoegen);
  }

  Future<void> accountMaken({
    required String adres,
    required String code,
    required String email,
    required String wachtwoord,
    bool samenvoegen = true,
  }) async {
    final s = normaliseerServer(adres);
    final pb = _maakClient(s, null);
    await pb
        .collection('users')
        .create(
          body: {'email': email.trim(), 'password': wachtwoord, 'passwordConfirm': wachtwoord, 'uitnodiging': code},
        );
    await pb.collection('users').authWithPassword(email.trim(), wachtwoord);
    await _verbind(pb, s, samenvoegen: samenvoegen);
  }

  Future<void> _verbind(PocketBase pb, String s, {required bool samenvoegen}) async {
    _pb = pb;
    server = s;
    laatsteFout = null;
    await _bewaarInstelling('server', s);
    await _bewaarInstelling('laatste', null);
    await _bewaarInstelling('laatsteSync', null);
    await _bewaarInstelling('vernieuwd', DateTime.now().toIso8601String());
    await _serverIds.delete(_db);
    if (samenvoegen) {
      // Alles wat op dit apparaat staat gaat mee, maar als oud gemarkeerd:
      // bestaat het al in het account, dan wint de versie uit het account.
      await _db.transaction((txn) async {
        for (final soort in syncSoorten) {
          for (final r in await _store(soort).find(txn)) {
            final gewijzigd = soort == 'recepten' ? _receptTijd(r.value) : 1;
            await _wachtrij.record(_sleutel(soort, r.key)).put(txn, gewijzigd);
          }
        }
      });
    } else {
      _ontvangen = true;
      try {
        await _db.transaction((txn) async {
          for (final soort in syncSoorten) {
            await _store(soort).delete(txn);
          }
          await _wachtrij.delete(txn);
        });
      } finally {
        _ontvangen = false;
      }
      // Eerst alles uit het account ophalen; pas daarna het scherm verversen
      // (anders zou de app eerst weer standaardcategorieën aanmaken).
      await synchroniseer();
      await naOntvangen();
    }
    _gaAan();
    notifyListeners();
  }

  int _receptTijd(Object? waarde) {
    if (waarde is Map) {
      final g = waarde['gewijzigd'];
      if (g is String) return DateTime.tryParse(g)?.millisecondsSinceEpoch ?? 1;
      if (g is int) return g;
    }
    return 1;
  }

  /// Nieuw wachtwoord instellen. De server trekt daarmee alle oude inlogsleutels in,
  /// dus dit apparaat logt meteen opnieuw in; andere apparaten moeten dat zelf doen.
  Future<void> wijzigWachtwoord({required String oud, required String nieuw}) async {
    final pb = _pb;
    if (pb == null || !verbonden) throw StateError('Niet ingelogd');
    final adres = email;
    _wisselt = true; // Niet synchroniseren met een ingetrokken sleutel.
    try {
      await _lopend;
      await pb
          .collection('users')
          .update(pb.authStore.record!.id, body: {'oldPassword': oud, 'password': nieuw, 'passwordConfirm': nieuw});
      await pb.collection('users').authWithPassword(adres, nieuw);
    } finally {
      _wisselt = false;
    }
    _gaAan();
    notifyListeners();
  }

  /// Wachtwoord vergeten: vraagt de server om een mail met een herstellink.
  /// De server zegt niet of het adres bestaat.
  Future<void> vraagHerstel({required String adres, required String email}) =>
      _maakClient(normaliseerServer(adres), null).collection('users').requestPasswordReset(email.trim());

  /// Stelt het nieuwe wachtwoord in met de link uit de herstelmail.
  Future<void> herstelWachtwoord(HerstelLink link, {required String nieuw}) =>
      _maakClient(link.server, null).collection('users').confirmPasswordReset(link.sleutel, nieuw, nieuw);

  /// Uitloggen: de recepten blijven op dit apparaat staan.
  Future<void> uitloggen() async {
    _periodiek?.cancel();
    _verstuurTimer?.cancel();
    try {
      await _stopRealtime?.call();
    } catch (_) {}
    _stopRealtime = null;
    _pb?.authStore.clear();
    _pb = null;
    await _instellingen.record('sync').delete(_db);
    await _wachtrij.delete(_db);
    await _serverIds.delete(_db);
    laatsteSync = null;
    laatsteFout = null;
    notifyListeners();
  }

  /// Maakt een nieuwe uitnodiging (alleen voor beheerders).
  Future<Uitnodiging> maakUitnodiging() async {
    final r = await _pb!.collection('uitnodigingen').create(body: {});
    return Uitnodiging(server: server!, code: r.getStringValue('code'));
  }

  // ---------------------------------------------------------------- delen

  /// Zet een kopie van een recept klaar voor een deellink en geeft de id terug.
  /// Nog een keer delen werkt dezelfde kopie bij, dus de link blijft gelijk.
  Future<String> deelRecept(String receptId, Map<String, Object?> data, Uint8List? foto) async {
    final pb = _pb;
    if (pb == null || !verbonden) throw StateError('Niet ingelogd');
    final eigenaar = pb.authStore.record!.id;
    final verzameling = pb.collection('gedeelde_recepten');
    List<http.MultipartFile> bestanden() => [
      if (foto != null)
        http.MultipartFile.fromBytes(
          'foto',
          foto,
          filename: 'foto${_extensie(base64Encode(foto.length > 12 ? foto.sublist(0, 12) : foto))}',
        ),
    ];
    final bestaand = await _metGeduld(
      () => verzameling.getList(perPage: 1, filter: pb.filter('receptId = {:id}', {'id': receptId})),
    );
    final RecordModel r;
    if (bestaand.items.isEmpty) {
      r = await _metGeduld(
        () => verzameling.create(body: {'eigenaar': eigenaar, 'receptId': receptId, 'data': data}, files: bestanden()),
      );
    } else {
      r = await _metGeduld(
        () => verzameling.update(
          bestaand.items.first.id,
          body: {'data': data, if (foto == null) 'foto': null},
          files: bestanden(),
        ),
      );
    }
    return r.id;
  }

  // ---------------------------------------------------------------- synchroniseren

  /// Haalt wijzigingen op en verstuurt de eigen wijzigingen. Veilig om vaak aan te roepen.
  Future<void> synchroniseer() {
    if (!verbonden || _wisselt) return Future.value();
    if (_lopend != null) {
      _nogEenKeer = true;
      return _lopend!;
    }
    final f = _rondes();
    _lopend = f;
    return f.whenComplete(() => _lopend = null);
  }

  Future<void> _rondes() async {
    bezig = true;
    notifyListeners();
    try {
      await _vernieuwInlog();
      do {
        _nogEenKeer = false;
        await _ophalen();
        await _versturen();
      } while (_nogEenKeer);
      laatsteFout = null;
      laatsteSync = DateTime.now();
      await _bewaarInstelling('laatsteSync', laatsteSync!.toIso8601String());
    } catch (e) {
      laatsteFout = foutTekst(e);
      if (e is ClientException && e.statusCode == 401) _pb?.authStore.clear();
    } finally {
      bezig = false;
      notifyListeners();
    }
  }

  Future<void> _ophalen() async {
    final pb = _pb!;
    final opgeslagen = await _instellingen.record('sync').get(_db) as Map?;
    final laatste = opgeslagen?['laatste'] as String?;
    final items = await pb
        .collection('gegevens')
        .getFullList(
          batch: 200,
          sort: 'updated',
          filter: laatste == null ? null : pb.filter('updated >= {:t}', {'t': laatste}),
        );
    if (items.isEmpty) {
      // Het laatst opgehaalde item hoort er altijd weer bij te zitten. Niets terug betekent
      // meestal dat de inlogsleutel is ingetrokken (wachtwoord gewijzigd): de server geeft dan
      // een lege lijst in plaats van een fout. Vernieuwen geeft in dat geval wel een 401.
      if (laatste != null) await pb.collection('users').authRefresh();
      return;
    }

    // Foto's eerst downloaden (buiten de database-transactie).
    final fotoBytes = <String, String>{};
    String? token;
    for (final it in items) {
      final bestand = it.getStringValue('foto');
      if (it.getStringValue('soort') != 'fotos' || it.getBoolValue('verwijderd') || bestand.isEmpty) continue;
      final k = _sleutel('fotos', it.getStringValue('sleutel'));
      final wacht = await _wachtrij.record(k).get(_db);
      if (wacht != null && wacht > it.getIntValue('gewijzigd')) continue; // eigen versie is nieuwer
      token ??= await pb.files.getToken();
      final url = pb.files.getURL(it, bestand, token: token);
      final antwoord = await (_httpClient?.call() ?? http.Client()).get(url);
      if (antwoord.statusCode == 200) fotoBytes[k] = base64Encode(antwoord.bodyBytes);
    }

    var veranderd = false;
    _ontvangen = true;
    try {
      await _db.transaction((txn) async {
        for (final it in items) {
          final soort = it.getStringValue('soort');
          if (!syncSoorten.contains(soort)) continue;
          final sleutel = it.getStringValue('sleutel');
          final k = _sleutel(soort, sleutel);
          await _serverIds.record(k).put(txn, it.id);
          final wacht = await _wachtrij.record(k).get(txn);
          final gewijzigd = it.getIntValue('gewijzigd');
          if (wacht != null && wacht > gewijzigd) continue; // eigen wijziging is nieuwer; die gaat zo de deur uit
          if (wacht != null) await _wachtrij.record(k).delete(txn);
          final rec = _store(soort).record(sleutel);
          if (it.getBoolValue('verwijderd')) {
            if (await rec.exists(txn)) {
              await rec.delete(txn);
              veranderd = true;
            }
          } else if (soort == 'fotos') {
            final b64 = fotoBytes[k];
            if (b64 != null) {
              await rec.put(txn, b64);
              veranderd = true;
            }
          } else {
            final data = it.data['data'];
            if (data != null && jsonEncode(await rec.get(txn)) != jsonEncode(data)) {
              await rec.put(txn, data);
              veranderd = true;
            }
          }
        }
        await _instellingen.record('sync').put(txn, {
          ...?(await _instellingen.record('sync').get(txn) as Map?)?.cast<String, Object?>(),
          'laatste': items.last.getStringValue('updated'),
        });
      });
    } finally {
      _ontvangen = false;
    }
    if (veranderd) await naOntvangen();
  }

  Future<void> _versturen() async {
    final pb = _pb!;
    final eigenaar = pb.authStore.record!.id;
    final lijst = await _wachtrij.find(_db);
    for (final w in lijst) {
      final scheiding = w.key.indexOf('|');
      final soort = w.key.substring(0, scheiding);
      final sleutel = w.key.substring(scheiding + 1);
      final waarde = await _store(soort).record(sleutel).get(_db);
      final body = <String, Object?>{
        'eigenaar': eigenaar,
        'soort': soort,
        'sleutel': sleutel,
        'gewijzigd': w.value,
        'verwijderd': waarde == null,
        'data': soort == 'fotos' || waarde == null ? null : waarde,
      };
      // Een bestand kan maar één keer verstuurd worden; daarom telkens opnieuw opbouwen.
      List<http.MultipartFile> bestanden() => [
        if (soort == 'fotos' && waarde is String)
          http.MultipartFile.fromBytes('foto', base64Decode(waarde), filename: 'foto${_extensie(waarde)}'),
      ];
      if (soort == 'fotos' && waarde == null) body['foto'] = null;

      final id = await _serverIds.record(w.key).get(_db);
      RecordModel? r;
      try {
        if (id != null) {
          try {
            r = await _metGeduld(() => pb.collection('gegevens').update(id, body: body, files: bestanden()));
          } on ClientException catch (e) {
            if (e.statusCode != 404) rethrow;
          }
        }
        r ??= await _maakOfZoek(pb, body, bestanden, eigenaar, soort, sleutel);
      } on ClientException catch (e) {
        // De server weigert dit onderdeel (bijvoorbeeld een foto van een onbekend type).
        // Overslaan, zodat de rest gewoon doorgaat.
        if (e.statusCode != 400) rethrow;
        overgeslagen++;
      }
      final serverId = r?.id;
      await _db.transaction((txn) async {
        if (serverId != null) await _serverIds.record(w.key).put(txn, serverId);
        // Alleen uit de wachtrij als er intussen niet opnieuw iets is gewijzigd.
        if (await _wachtrij.record(w.key).get(txn) == w.value) await _wachtrij.record(w.key).delete(txn);
      });
    }
  }

  /// Aantal onderdelen dat de server weigerde (sinds het opstarten).
  int overgeslagen = 0;

  Future<RecordModel> _maakOfZoek(
    PocketBase pb,
    Map<String, Object?> body,
    List<http.MultipartFile> Function() bestanden,
    String eigenaar,
    String soort,
    String sleutel,
  ) async {
    try {
      return await _metGeduld(() => pb.collection('gegevens').create(body: body, files: bestanden()));
    } on ClientException catch (e) {
      if (e.statusCode != 400) rethrow;
      // Bestaat het al (bijvoorbeeld vanaf een ander apparaat)? Dan opzoeken en bijwerken.
      final RecordModel bestaand;
      try {
        bestaand = await pb
            .collection('gegevens')
            .getFirstListItem(
              pb.filter('eigenaar = {:e} && soort = {:s} && sleutel = {:k}', {'e': eigenaar, 's': soort, 'k': sleutel}),
            );
      } on ClientException catch (_) {
        throw e; // bestaat niet: de oorspronkelijke weigering doorgeven
      }
      if (bestaand.getIntValue('gewijzigd') > (body['gewijzigd'] as int)) return bestaand; // server is nieuwer
      return _metGeduld(() => pb.collection('gegevens').update(bestaand.id, body: body, files: bestanden()));
    }
  }

  /// Bij "te veel verzoeken" (429) even wachten en opnieuw proberen.
  Future<T> _metGeduld<T>(Future<T> Function() actie) async {
    for (var poging = 1; ; poging++) {
      try {
        return await actie();
      } on ClientException catch (e) {
        if (e.statusCode != 429 || poging >= 6) rethrow;
        await Future<void>.delayed(Duration(seconds: 2 * poging));
      }
    }
  }

  String _extensie(String b64) {
    if (b64.startsWith('iVBOR')) return '.png';
    if (b64.startsWith('UklGR')) return '.webp';
    return '.jpg';
  }

  @override
  void dispose() {
    _periodiek?.cancel();
    _verstuurTimer?.cancel();
    super.dispose();
  }
}
