import 'dart:convert';

import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../theme.dart';
import '../versie.dart';

const _groen = Color(0xFF3FA34D);
const _rood = Color(0xFFD9534F);

/// Spraakwolk met tekstregels en een potlood.
const feedbackSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
<path d="M13 17H47a6 6 0 0 1 6 6V43a6 6 0 0 1-6 6H38l-7 6-7-6H13a6 6 0 0 1-6-6V23a6 6 0 0 1 6-6z" fill="#FFFFFF" stroke="#3A3A3A" stroke-width="3.4" stroke-linejoin="round"/>
<path d="M14.5 27H35M14.5 33.5H33M14.5 40.5H41" stroke="#3A3A3A" stroke-width="3.4" stroke-linecap="round"/>
<g transform="rotate(33 46 22)">
<path d="M42.5 3.5h7a1.8 1.8 0 0 1 1.8 1.8V29l-5.3 9-5.3-9V5.3a1.8 1.8 0 0 1 1.8-1.8z" fill="#3A3A3A" stroke="#FFFFFF" stroke-width="3.2" stroke-linejoin="round"/>
<path d="M40.7 9.5h10.6" stroke="#FFFFFF" stroke-width="1.6"/>
<path d="M43.6 31.3h4.8l-2.4 4.1z" fill="#FFFFFF"/>
</g>
</svg>''';

/// Het kleine lipje in de rechterkantlijn dat het feedbackformulier opent.
class FeedbackLipje extends StatelessWidget {
  const FeedbackLipje({super.key, required this.pagina});

  /// Waar in de app de gebruiker is op het moment van tikken.
  final String Function() pagina;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Feedback of idee sturen',
    child: Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: Colors.black38,
      borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
      child: InkWell(
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(16)),
        onTap: () => toonFeedback(context, pagina()),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(9, 9, 7, 9),
          child: SvgPicture.string(feedbackSvg, width: 36, height: 36),
        ),
      ),
    ),
  );
}

Future<void> toonFeedback(BuildContext context, String pagina) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  useSafeArea: true,
  backgroundColor: Colors.white,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
  builder: (_) => _FeedbackFormulier(pagina: pagina),
);

class _FeedbackFormulier extends StatefulWidget {
  const _FeedbackFormulier({required this.pagina});
  final String pagina;

  @override
  State<_FeedbackFormulier> createState() => _FeedbackFormulierState();
}

class _FeedbackFormulierState extends State<_FeedbackFormulier> {
  final _bericht = TextEditingController();
  final _contact = TextEditingController();
  bool? _tevreden;
  String _soort = 'Idee';
  bool _bezig = false;
  String? _fout;

  @override
  void dispose() {
    _bericht.dispose();
    _contact.dispose();
    super.dispose();
  }

  Future<void> _verstuur() async {
    if (_bericht.text.trim().isEmpty) {
      setState(() => _fout = 'Schrijf eerst je idee of opmerking');
      return;
    }
    if (feedbackFormulier.isEmpty) {
      setState(() => _fout = 'Feedback versturen is nog niet ingesteld.');
      return;
    }
    setState(() {
      _bezig = true;
      _fout = null;
    });
    try {
      final antwoord = await http
          .post(
            Uri.parse('https://formspree.io/f/$feedbackFormulier'),
            headers: {'Accept': 'application/json', 'Content-Type': 'application/json'},
            body: jsonEncode({
              'soort': _soort,
              'stemming': switch (_tevreden) {
                true => 'tevreden',
                false => 'ontevreden',
                null => '-',
              },
              'bericht': _bericht.text.trim(),
              'contact': _contact.text.trim(),
              'onderdeel': widget.pagina,
              'versie': appVersie,
              'apparaat': kIsWeb ? 'webapp (${defaultTargetPlatform.name})' : defaultTargetPlatform.name,
              '_subject': 'Recepten: $_soort',
            }),
          )
          .timeout(const Duration(seconds: 20));
      if (antwoord.statusCode >= 300) throw Exception(antwoord.statusCode);
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('Bedankt! Je bericht is verstuurd.')));
    } catch (_) {
      if (mounted) {
        setState(() {
          _bezig = false;
          _fout = 'Versturen lukte niet. Heb je internet? Probeer het zo nog eens.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.watch<AppState>().accent;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(color: lijn, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Row(
              children: [
                SvgPicture.string(feedbackSvg, width: 34, height: 34),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Idee of opmerking?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Wat vind je van de app, wat kan beter of wat mis je? Je bericht gaat naar de maker.',
              style: TextStyle(color: gedempt, fontSize: 13.5),
            ),
            const SizedBox(height: 4),
            Text('Over: ${widget.pagina}', style: const TextStyle(color: gedempt, fontSize: 12.5)),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _Stemming(
                    gekozen: _tevreden == true,
                    kleur: _groen,
                    icoon: Icons.sentiment_satisfied_alt,
                    tekst: 'Tevreden',
                    onTap: () => setState(() => _tevreden = _tevreden == true ? null : true),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _Stemming(
                    gekozen: _tevreden == false,
                    kleur: _rood,
                    icoon: Icons.sentiment_dissatisfied,
                    tekst: 'Niet tevreden',
                    onTap: () => setState(() => _tevreden = _tevreden == false ? null : false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              children: [
                for (final s in const ['Idee', 'Iets werkt niet', 'Anders'])
                  ChoiceChip(
                    label: Text(s),
                    selected: _soort == s,
                    backgroundColor: const Color(0xFFDDE3E8),
                    selectedColor: Color.lerp(accent, Colors.white, 0.6),
                    checkmarkColor: Colors.black,
                    side: BorderSide.none,
                    labelStyle: const TextStyle(color: Colors.black, fontWeight: FontWeight.w600),
                    onSelected: (_) => setState(() => _soort = s),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _bericht,
              minLines: 4,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) {
                if (_fout != null) setState(() => _fout = null);
              },
              decoration: const InputDecoration(hintText: 'Vertel het maar…'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _contact,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(hintText: 'Je naam of e-mail (alleen als je antwoord wilt)'),
            ),
            if (_fout != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_fout!, style: const TextStyle(color: Color(0xFFB42318), fontSize: 13.5)),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _bezig ? null : _verstuur,
              icon: _bezig
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send),
              label: const Text('Versturen'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stemming extends StatelessWidget {
  const _Stemming({
    required this.gekozen,
    required this.kleur,
    required this.icoon,
    required this.tekst,
    required this.onTap,
  });
  final bool gekozen;
  final Color kleur;
  final IconData icoon;
  final String tekst;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: gekozen ? Color.lerp(kleur, Colors.white, 0.85) : Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: BorderSide(color: gekozen ? kleur : lijn, width: gekozen ? 2 : 1),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          children: [
            Icon(icoon, color: kleur, size: 34),
            const SizedBox(height: 4),
            Text(tekst, style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    ),
  );
}
