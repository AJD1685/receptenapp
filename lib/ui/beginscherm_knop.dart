import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

import '../data/beginscherm.dart';
import '../theme.dart';

/// Moet de knop "Op beginscherm zetten" er staan? Alleen in de webapp, en niet als die
/// al vanaf het beginscherm geopend is.
bool get beginschermKnopTonen => kIsWeb && !alsAppGeopend;

/// Knop onder Instellingen om de webapp als app op het beginscherm te zetten.
class BeginschermKnop extends StatelessWidget {
  const BeginschermKnop({super.key, required this.accent});
  final Color accent;

  Future<void> _druk(BuildContext context) async {
    if (kanDirectInstalleren) {
      final gelukt = await installeer();
      if (gelukt && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Recepten staat nu bij je apps.')));
      }
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Op je beginscherm zetten'),
        content: isApple
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Stap(accent, Icons.ios_share, 'Tik op de Deel-knop: onderin Safari, of rechtsboven in Chrome.'),
                  _Stap(accent, Icons.add_box_outlined, 'Kies Zet op beginscherm. Scrol zo nodig iets omlaag.'),
                  _Stap(accent, Icons.check_circle_outline, 'Tik op Voeg toe. Recepten staat dan tussen je apps.'),
                ],
              )
            : const Text(
                'Zoek in het menu van je browser naar Installeren, App installeren of Toevoegen aan '
                'beginscherm. In Safari op de Mac: Archief › Voeg toe aan Dock.',
              ),
        actions: [TextButton(onPressed: () => Navigator.of(c).pop(), child: const Text('OK'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Zet Recepten als app op je telefoon of computer. Dan open je hem met één tik, zonder adresbalk.',
        style: TextStyle(color: gedempt, fontSize: 13.5),
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: accent,
          side: BorderSide(color: accent),
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        icon: const Icon(Icons.add_to_home_screen),
        label: const Text('Op beginscherm zetten'),
        onPressed: () => _druk(context),
      ),
    ],
  );
}

class _Stap extends StatelessWidget {
  const _Stap(this.accent, this.icoon, this.tekst);
  final Color accent;
  final IconData icoon;
  final String tekst;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icoon, color: accent),
        const SizedBox(width: 12),
        Expanded(child: Text(tekst)),
      ],
    ),
  );
}
