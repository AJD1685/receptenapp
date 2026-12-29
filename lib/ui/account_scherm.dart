import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/sync.dart';
import '../theme.dart';
import '../versie.dart';
import 'scherm.dart';
import 'wachtwoord_vergeten_scherm.dart';

/// Inloggen of een account maken voor synchroniseren tussen apparaten.
class AccountScherm extends StatefulWidget {
  const AccountScherm({super.key, this.uitnodiging, this.email = '', this.server});

  /// Uit een uitnodigingslink: dan opent het scherm op "Account maken" met de code ingevuld.
  final Uitnodiging? uitnodiging;

  /// Vast ingevuld bij het inloggen, bijvoorbeeld na het herstellen van een wachtwoord.
  final String email;
  final String? server;

  @override
  State<AccountScherm> createState() => _AccountSchermState();
}

class _AccountSchermState extends State<AccountScherm> {
  late bool _nieuw = widget.uitnodiging != null;
  late final _code = TextEditingController(text: widget.uitnodiging?.leesbaar ?? '');
  final _server = TextEditingController();
  late final _email = TextEditingController(text: widget.email);
  final _wachtwoord = TextEditingController();
  bool _andereServer = false;
  bool _toon = false;
  bool _samenvoegen = true;
  bool _bezig = false;
  String? _fout;

  // Alleen https:// weglaten: dat vult de app zelf weer aan (http:// niet).
  static String _hostVan(String adres) => adres.replaceFirst(RegExp(r'^https://'), '');

  @override
  void initState() {
    super.initState();
    final adres =
        widget.uitnodiging?.server ?? widget.server ?? context.read<AppState>().sync.server ?? standaardServer;
    _server.text = _hostVan(adres);
    _andereServer = normaliseerServer(adres) != normaliseerServer(standaardServer);
  }

  @override
  void dispose() {
    for (final c in [_code, _server, _email, _wachtwoord]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _adres => _server.text.trim().isEmpty ? standaardServer : normaliseerServer(_server.text);

  Future<void> _verstuur() async {
    final sync = context.read<AppState>().sync;
    final email = _email.text.trim();
    final wachtwoord = _wachtwoord.text;
    // Een geplakte link mag ook: die bevat de code (en soms een ander serveradres).
    final uitnodiging = _nieuw ? Uitnodiging.uitTekst(_code.text, standaardServer: _adres) : null;
    String? fout;
    if (_nieuw && uitnodiging == null) fout = 'Vul de uitnodigingscode in die je hebt gekregen.';
    if (!email.contains('@')) fout ??= 'Vul je e-mailadres in.';
    if (wachtwoord.length < 8) fout ??= 'Het wachtwoord moet minstens 8 tekens hebben.';
    if (fout != null) {
      setState(() => _fout = fout);
      return;
    }
    setState(() {
      _bezig = true;
      _fout = null;
    });
    try {
      if (_nieuw) {
        await sync.accountMaken(
          adres: uitnodiging!.server,
          code: uitnodiging.code,
          email: email,
          wachtwoord: wachtwoord,
        );
      } else {
        await sync.inloggen(adres: _adres, email: email, wachtwoord: wachtwoord, samenvoegen: _samenvoegen);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_nieuw ? 'Account gemaakt. Je recepten worden gesynchroniseerd.' : 'Ingelogd.')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _fout = foutTekst(e));
    } finally {
      if (mounted) setState(() => _bezig = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final accent = state.accent;
    final heeftRecepten = state.recepten.isNotEmpty;

    InputDecoration veld(String label, {String? hint, String? hulp, Widget? achter}) =>
        InputDecoration(labelText: label, hintText: hint, helperText: hulp, helperMaxLines: 2, suffixIcon: achter);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Synchroniseren', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: AutofillGroup(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            const Text(
              'Met een account staan je recepten, foto’s, categorieën en planner op al je apparaten: '
              'telefoon, tablet en computer.',
              style: TextStyle(color: gedempt, fontSize: 14.5, height: 1.35),
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Inloggen'), icon: Icon(Icons.login)),
                ButtonSegment(value: true, label: Text('Account maken'), icon: Icon(Icons.person_add_alt)),
              ],
              selected: {_nieuw},
              showSelectedIcon: false,
              onSelectionChanged: (s) => setState(() {
                _nieuw = s.first;
                _fout = null;
              }),
            ),
            const SizedBox(height: 18),
            if (_nieuw) ...[
              TextField(
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                inputFormatters: [_CodeHoofdletters()],
                style: const TextStyle(fontSize: 18, letterSpacing: 2, fontWeight: FontWeight.w600),
                decoration: veld(
                  'Uitnodigingscode',
                  hint: 'K7P4-Q9XM',
                  hulp: 'Gekregen van de beheerder. Een uitnodigingslink plakken mag ook.',
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              decoration: veld('E-mailadres'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _wachtwoord,
              obscureText: !_toon,
              autocorrect: false,
              autofillHints: [_nieuw ? AutofillHints.newPassword : AutofillHints.password],
              onSubmitted: (_) => _verstuur(),
              decoration: veld(
                _nieuw ? 'Kies een wachtwoord' : 'Wachtwoord',
                hulp: _nieuw ? 'Minstens 8 tekens' : null,
                achter: IconButton(
                  tooltip: _toon ? 'Wachtwoord verbergen' : 'Wachtwoord tonen',
                  icon: Icon(_toon ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                  onPressed: () => setState(() => _toon = !_toon),
                ),
              ),
            ),
            if (!_nieuw)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: accent),
                  onPressed: () => Navigator.of(context).push(
                    scherm('Wachtwoord vergeten', WachtwoordVergetenScherm(server: _adres, email: _email.text.trim())),
                  ),
                  child: const Text('Wachtwoord vergeten?'),
                ),
              ),
            if (!_nieuw && heeftRecepten) ...[
              const SizedBox(height: 6),
              const Text('Recepten die nu op dit apparaat staan', style: TextStyle(fontWeight: FontWeight.w700)),
              RadioGroup<bool>(
                groupValue: _samenvoegen,
                onChanged: (v) => setState(() => _samenvoegen = v ?? true),
                child: const Column(
                  children: [
                    RadioListTile<bool>(
                      value: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('Toevoegen aan mijn account'),
                      subtitle: Text('Niets gaat verloren'),
                    ),
                    RadioListTile<bool>(
                      value: false,
                      contentPadding: EdgeInsets.zero,
                      title: Text('Vervangen door mijn account'),
                      subtitle: Text('Bijvoorbeeld als hier alleen voorbeeldrecepten staan'),
                    ),
                  ],
                ),
              ),
            ],
            if (_nieuw && heeftRecepten)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text(
                  'De recepten die nu op dit apparaat staan, gaan mee naar je nieuwe account.',
                  style: TextStyle(color: gedempt, fontSize: 13.5),
                ),
              ),
            if (_andereServer) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _server,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: veld('Adres van de server', hint: _hostVan(standaardServer)),
              ),
            ],
            if (_fout != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  _fout!,
                  style: const TextStyle(color: Color(0xFFB42318), fontWeight: FontWeight.w600),
                ),
              ),
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _bezig ? null : _verstuur,
              child: _bezig
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                    )
                  : Text(_nieuw ? 'Account maken' : 'Inloggen', style: const TextStyle(fontSize: 16)),
            ),
            if (!_nieuw)
              const Padding(
                padding: EdgeInsets.only(top: 14),
                child: Text(
                  'Nog geen account? Vraag de beheerder om een uitnodigingscode.',
                  style: TextStyle(color: gedempt, fontSize: 13.5),
                ),
              ),
            if (!_andereServer)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: gedempt, padding: EdgeInsets.zero),
                  onPressed: () => setState(() => _andereServer = true),
                  child: const Text('Andere server gebruiken'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Toont een getypte code in hoofdletters; een geplakte link blijft zoals hij is.
class _CodeHoofdletters extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oud, TextEditingValue nieuw) =>
      nieuw.text.contains('/') ? nieuw : nieuw.copyWith(text: nieuw.text.toUpperCase());
}
