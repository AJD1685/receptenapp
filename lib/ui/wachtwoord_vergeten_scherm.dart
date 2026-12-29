import 'package:flutter/services.dart' show TextInput;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/sync.dart';
import '../theme.dart';
import '../versie.dart';
import 'account_scherm.dart';
import 'scherm.dart';

const _uitleg = TextStyle(color: gedempt, fontSize: 14.5, height: 1.35);
const _foutStijl = TextStyle(color: Color(0xFFB42318), fontWeight: FontWeight.w600);

/// Wachtwoord vergeten: een mail aanvragen met een link om een nieuw wachtwoord te kiezen.
class WachtwoordVergetenScherm extends StatefulWidget {
  const WachtwoordVergetenScherm({super.key, required this.server, this.email = ''});
  final String server;
  final String email;

  @override
  State<WachtwoordVergetenScherm> createState() => _WachtwoordVergetenSchermState();
}

class _WachtwoordVergetenSchermState extends State<WachtwoordVergetenScherm> {
  late final _email = TextEditingController(text: widget.email);
  var _bezig = false;
  String? _fout;
  String? _verstuurdNaar;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _verstuur() async {
    if (_bezig) return;
    final email = _email.text.trim();
    if (!email.contains('@')) return setState(() => _fout = 'Vul je e-mailadres in.');
    setState(() {
      _bezig = true;
      _fout = null;
    });
    try {
      await context.read<AppState>().sync.vraagHerstel(adres: widget.server, email: email);
      if (mounted) setState(() => _verstuurdNaar = email);
    } catch (e) {
      if (mounted) setState(() => _fout = foutTekst(e));
    } finally {
      if (mounted) setState(() => _bezig = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.watch<AppState>().accent;
    final naar = _verstuurdNaar;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Wachtwoord vergeten', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: naar != null
            ? [
                Icon(Icons.mark_email_read_outlined, size: 56, color: accent),
                const SizedBox(height: 16),
                Text(
                  'Als $naar bij ons bekend is, krijg je binnen een paar minuten een mail.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Tik in de mail op de link en kies een nieuw wachtwoord. De link is 30 minuten geldig. '
                  'Geen mail? Kijk ook bij ongewenste mail (spam).',
                  textAlign: TextAlign.center,
                  style: _uitleg,
                ),
                const SizedBox(height: 24),
                _Knop('Terug naar inloggen', accent, () => Navigator.of(context).pop()),
              ]
            : [
                const Text(
                  'Vul het e-mailadres van je account in. Je krijgt een mail met een link om een nieuw '
                  'wachtwoord te kiezen.',
                  style: _uitleg,
                ),
                const SizedBox(height: 18),
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.email],
                  onSubmitted: (_) => _verstuur(),
                  decoration: const InputDecoration(labelText: 'E-mailadres'),
                ),
                if (_fout != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: Text(_fout!, style: _foutStijl),
                  ),
                const SizedBox(height: 20),
                _Knop(_bezig ? 'Bezig…' : 'Stuur herstelmail', accent, _bezig ? null : _verstuur),
              ],
      ),
    );
  }
}

/// Geopend via de link in de herstelmail: een nieuw wachtwoord kiezen.
class NieuwWachtwoordScherm extends StatefulWidget {
  const NieuwWachtwoordScherm({super.key, required this.link});
  final HerstelLink link;

  @override
  State<NieuwWachtwoordScherm> createState() => _NieuwWachtwoordSchermState();
}

class _NieuwWachtwoordSchermState extends State<NieuwWachtwoordScherm> {
  final _nieuw = TextEditingController();
  final _nogmaals = TextEditingController();
  var _toon = false;
  var _bezig = false;
  String? _fout;

  @override
  void dispose() {
    _nieuw.dispose();
    _nogmaals.dispose();
    super.dispose();
  }

  Future<void> _bewaar() async {
    if (_bezig) return;
    final fout = _nieuw.text.length < 8
        ? 'Het wachtwoord moet minstens 8 tekens hebben.'
        : _nieuw.text != _nogmaals.text
        ? 'De wachtwoorden zijn niet gelijk.'
        : null;
    setState(() {
      _fout = fout;
      _bezig = fout == null;
    });
    if (fout != null) return;
    try {
      await context.read<AppState>().sync.herstelWachtwoord(widget.link, nieuw: _nieuw.text);
      TextInput.finishAutofillContext();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Je wachtwoord is gewijzigd. Log in met je nieuwe wachtwoord.')));
      await Navigator.of(context).pushReplacement(
        scherm<void>('Synchroniseren', AccountScherm(email: widget.link.email, server: widget.link.server)),
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _fout = foutTekst(e);
          _bezig = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.watch<AppState>().accent;
    final link = widget.link;
    final voor = link.email.isEmpty ? '' : ' voor ${link.email}';
    // Een ander serveradres laten zien: daar gaat het nieuwe wachtwoord heen.
    final server = link.server == normaliseerServer(standaardServer) ? '' : ' op ${link.server}';
    Widget veld(String label, TextEditingController c, {String? hulp, Widget? achter}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        obscureText: !_toon,
        autocorrect: false,
        autofillHints: const [AutofillHints.newPassword],
        decoration: InputDecoration(labelText: label, helperText: hulp, suffixIcon: achter),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Nieuw wachtwoord', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: AutofillGroup(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text('Kies een nieuw wachtwoord$voor$server. Daarna log je op al je apparaten opnieuw in.', style: _uitleg),
            const SizedBox(height: 18),
            veld(
              'Nieuw wachtwoord',
              _nieuw,
              hulp: 'Minstens 8 tekens',
              achter: IconButton(
                tooltip: _toon ? 'Wachtwoorden verbergen' : 'Wachtwoorden tonen',
                icon: Icon(_toon ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _toon = !_toon),
              ),
            ),
            veld('Nieuw wachtwoord nog een keer', _nogmaals),
            if (_fout != null) Text(_fout!, style: _foutStijl),
            const SizedBox(height: 16),
            _Knop(_bezig ? 'Bezig…' : 'Wachtwoord opslaan', accent, _bezig ? null : _bewaar),
          ],
        ),
      ),
    );
  }
}

class _Knop extends StatelessWidget {
  const _Knop(this.tekst, this.accent, this.onTap);
  final String tekst;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: accent,
      minimumSize: const Size.fromHeight(50),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    onPressed: onTap,
    child: Text(tekst, style: const TextStyle(fontSize: 16)),
  );
}
