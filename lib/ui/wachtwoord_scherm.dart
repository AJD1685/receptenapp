import 'package:flutter/services.dart' show TextInput;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/sync.dart';
import '../theme.dart';
import 'scherm.dart';
import 'wachtwoord_vergeten_scherm.dart';

/// Een nieuw wachtwoord kiezen voor het eigen account.
class WachtwoordScherm extends StatefulWidget {
  const WachtwoordScherm({super.key});

  @override
  State<WachtwoordScherm> createState() => _WachtwoordSchermState();
}

class _WachtwoordSchermState extends State<WachtwoordScherm> {
  final _oud = TextEditingController();
  final _nieuw = TextEditingController();
  final _nogmaals = TextEditingController();
  var _toon = false;
  var _bezig = false;
  String? _fout;

  @override
  void dispose() {
    _oud.dispose();
    _nieuw.dispose();
    _nogmaals.dispose();
    super.dispose();
  }

  Future<void> _bewaar() async {
    if (_bezig) return;
    final fout = _oud.text.isEmpty
        ? 'Vul je huidige wachtwoord in.'
        : _nieuw.text.length < 8
        ? 'Het wachtwoord moet minstens 8 tekens hebben.'
        : _nieuw.text != _nogmaals.text
        ? 'De nieuwe wachtwoorden zijn niet gelijk.'
        : null;
    setState(() {
      _fout = fout;
      _bezig = fout == null;
    });
    if (fout != null) return;
    try {
      await context.read<AppState>().sync.wijzigWachtwoord(oud: _oud.text, nieuw: _nieuw.text);
      TextInput.finishAutofillContext();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Je wachtwoord is gewijzigd.')));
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
    Widget veld(String label, TextEditingController c, String autofill, {String? hulp, Widget? achter}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        obscureText: !_toon,
        autocorrect: false,
        autofillHints: [autofill],
        decoration: InputDecoration(labelText: label, helperText: hulp, suffixIcon: achter),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Wachtwoord wijzigen', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: AutofillGroup(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text(
              'Kies een nieuw wachtwoord voor ${state.sync.email}. '
              'Op je andere apparaten log je daarna één keer opnieuw in.',
              style: const TextStyle(color: gedempt, fontSize: 14.5, height: 1.35),
            ),
            const SizedBox(height: 18),
            veld(
              'Huidig wachtwoord',
              _oud,
              AutofillHints.password,
              achter: IconButton(
                tooltip: _toon ? 'Wachtwoorden verbergen' : 'Wachtwoorden tonen',
                icon: Icon(_toon ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                onPressed: () => setState(() => _toon = !_toon),
              ),
            ),
            veld('Nieuw wachtwoord', _nieuw, AutofillHints.newPassword, hulp: 'Minstens 8 tekens'),
            veld('Nieuw wachtwoord nog een keer', _nogmaals, AutofillHints.newPassword),
            if (_fout != null)
              Text(
                _fout!,
                style: const TextStyle(color: Color(0xFFB42318), fontWeight: FontWeight.w600),
              ),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: state.accent,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _bezig ? null : _bewaar,
              child: Text(_bezig ? 'Bezig…' : 'Wachtwoord wijzigen', style: const TextStyle(fontSize: 16)),
            ),
            const SizedBox(height: 14),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: state.accent),
              onPressed: () => Navigator.of(context).push(
                scherm(
                  'Wachtwoord vergeten',
                  WachtwoordVergetenScherm(server: state.sync.server!, email: state.sync.email),
                ),
              ),
              child: const Text('Huidig wachtwoord vergeten?'),
            ),
          ],
        ),
      ),
    );
  }
}
