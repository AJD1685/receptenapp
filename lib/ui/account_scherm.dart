import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/sync.dart';
import '../theme.dart';

/// Inloggen of een account maken voor synchroniseren tussen apparaten.
class AccountScherm extends StatefulWidget {
  const AccountScherm({super.key, this.uitnodiging});

  /// Uit een uitnodigingslink: dan opent het scherm op "Account maken".
  final Uitnodiging? uitnodiging;

  @override
  State<AccountScherm> createState() => _AccountSchermState();
}

class _AccountSchermState extends State<AccountScherm> {
  late bool _nieuw = widget.uitnodiging != null;
  late final _server = TextEditingController(text: _hostVan(widget.uitnodiging?.server ?? ''));
  final _link = TextEditingController();
  final _email = TextEditingController();
  final _wachtwoord = TextEditingController();
  late Uitnodiging? _uitnodiging = widget.uitnodiging;
  bool _toon = false;
  bool _samenvoegen = true;
  bool _bezig = false;
  String? _fout;

  static String _hostVan(String adres) => adres.replaceFirst(RegExp(r'^https://'), '');

  @override
  void initState() {
    super.initState();
    final eerder = context.read<AppState>().sync.server;
    if (_server.text.isEmpty && eerder != null) _server.text = _hostVan(eerder);
  }

  @override
  void dispose() {
    for (final c in [_server, _link, _email, _wachtwoord]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _verstuur() async {
    final sync = context.read<AppState>().sync;
    final email = _email.text.trim();
    final wachtwoord = _wachtwoord.text;
    String? fout;
    if (_nieuw && _uitnodiging == null) fout = 'Plak eerst de uitnodigingslink die je hebt gekregen.';
    if (!_nieuw && _server.text.trim().isEmpty) fout = 'Vul het adres van de server in.';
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
          adres: _uitnodiging!.server,
          code: _uitnodiging!.code,
          email: email,
          wachtwoord: wachtwoord,
        );
      } else {
        await sync.inloggen(adres: _server.text, email: email, wachtwoord: wachtwoord, samenvoegen: _samenvoegen);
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

  void _leesLink(String tekst) {
    setState(() {
      _uitnodiging = Uitnodiging.uitLink(tekst);
      _fout = tekst.trim().isNotEmpty && _uitnodiging == null ? 'Dit is geen geldige uitnodigingslink.' : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final accent = state.accent;
    final heeftRecepten = state.recepten.isNotEmpty;

    InputDecoration veld(String label, {String? hint, String? hulp, Widget? achter}) =>
        InputDecoration(labelText: label, hintText: hint, helperText: hulp, suffixIcon: achter);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Synchroniseren', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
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
            if (_uitnodiging != null)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: zacht(accent), borderRadius: BorderRadius.circular(14)),
                child: Row(
                  children: [
                    Icon(Icons.mark_email_read_outlined, color: accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Je bent uitgenodigd voor ${_hostVan(_uitnodiging!.server)}. '
                        'Kies hieronder je e-mailadres en een wachtwoord.',
                        style: const TextStyle(height: 1.3),
                      ),
                    ),
                  ],
                ),
              )
            else
              TextField(
                controller: _link,
                onChanged: _leesLink,
                keyboardType: TextInputType.url,
                decoration: veld('Uitnodigingslink', hint: 'Plak hier de link die je hebt gekregen'),
              ),
          ] else
            TextField(
              controller: _server,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: veld('Adres van de server', hint: 'bijvoorbeeld naam.duckdns.org'),
            ),
          const SizedBox(height: 12),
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
          if (!_nieuw && heeftRecepten) ...[
            const SizedBox(height: 18),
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
                'Nog geen account? Vraag de beheerder van de server om een uitnodigingslink.',
                style: TextStyle(color: gedempt, fontSize: 13.5),
              ),
            ),
        ],
      ),
    );
  }
}
