import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_state.dart';
import '../data/sync.dart';
import '../theme.dart';
import '../versie.dart';
import 'account_scherm.dart';
import 'scherm.dart';
import 'wachtwoord_scherm.dart';

/// Het blok "Synchroniseren" in Instellingen.
class SyncInstellingen extends StatelessWidget {
  const SyncInstellingen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final accent = state.accent;
    return ListenableBuilder(
      listenable: state.sync,
      builder: (context, _) {
        final sync = state.sync;
        if (!sync.verbonden) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                sync.server != null && sync.laatsteFout != null
                    ? 'Je bent uitgelogd. Log opnieuw in om verder te synchroniseren.'
                    : 'Zet je recepten op al je apparaten: telefoon, tablet en computer. '
                          'Je hebt een account nodig op de Recepten-server.',
                style: const TextStyle(color: gedempt, fontSize: 13.5),
              ),
              const SizedBox(height: 12),
              _Knop(
                tekst: 'Inloggen of account maken',
                icoon: Icons.sync,
                accent: accent,
                gevuld: true,
                onTap: () => Navigator.of(context).push(scherm('Synchroniseren', const AccountScherm())),
              ),
            ],
          );
        }
        final status = sync.bezig
            ? 'Bezig met synchroniseren…'
            : sync.laatsteFout ??
                  (sync.laatsteSync == null
                      ? 'Nog niet gesynchroniseerd'
                      : 'Bijgewerkt ${_wanneer(sync.laatsteSync!)}');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: tegelKleurLicht(accent), borderRadius: BorderRadius.circular(14)),
              child: Row(
                children: [
                  Icon(
                    sync.laatsteFout != null ? Icons.sync_problem : Icons.cloud_done_outlined,
                    color: sync.laatsteFout != null ? const Color(0xFFB42318) : accent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sync.email, style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          status,
                          style: TextStyle(
                            fontSize: 13,
                            color: sync.laatsteFout != null ? const Color(0xFFB42318) : gedempt,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Knop(
                  tekst: 'Nu synchroniseren',
                  icoon: Icons.sync,
                  accent: accent,
                  onTap: sync.bezig ? null : () => sync.synchroniseer(),
                ),
                if (sync.beheerder)
                  _Knop(
                    tekst: 'Iemand uitnodigen',
                    icoon: Icons.person_add_alt,
                    accent: accent,
                    onTap: () => _nodigUit(context, sync),
                  ),
                _Knop(
                  tekst: 'Wachtwoord wijzigen',
                  icoon: Icons.lock_reset,
                  accent: accent,
                  onTap: () => Navigator.of(context).push(scherm('Wachtwoord wijzigen', const WachtwoordScherm())),
                ),
                _Knop(tekst: 'Uitloggen', icoon: Icons.logout, accent: accent, onTap: () => _uitloggen(context, sync)),
              ],
            ),
          ],
        );
      },
    );
  }

  static String _wanneer(DateTime d) {
    final nu = DateTime.now();
    final tijd = '${d.hour}:${'${d.minute}'.padLeft(2, '0')}';
    if (d.year == nu.year && d.month == nu.month && d.day == nu.day) return 'om $tijd';
    return 'op ${d.day}-${d.month} om $tijd';
  }

  Future<void> _nodigUit(BuildContext context, SyncDienst sync) async {
    final messenger = ScaffoldMessenger.of(context);
    final Uitnodiging uitnodiging;
    try {
      uitnodiging = await sync.maakUitnodiging();
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(foutTekst(e))));
      return;
    }
    if (!context.mounted) return;
    final accent = context.read<AppState>().accent;
    final code = uitnodiging.leesbaar;
    final link = uitnodiging.alsLink(webAppAdres, standaardServer: standaardServer);
    final bericht =
        'Je bent uitgenodigd voor Recepten, een app om recepten te bewaren, te plannen en te koken!\n\n'
        'Open deze link en maak een account. De code is al ingevuld:\n$link\n\n'
        'De uitnodiging werkt één keer en is 7 dagen geldig. Daarna open je Recepten altijd via:\n$webAppAdres\n\n'
        'Wil je Recepten als app op je telefoon?\n'
        '• iPhone: tik in de webapp bij Instellingen op "Op beginscherm zetten".\n'
        '• Android: download de app via ${webAppAdres}android/\n\n'
        'Log in de app in met hetzelfde account. Heb je nog geen account gemaakt? '
        'Dan kan dat ook in de app, met deze code: $code';
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Uitnodiging'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Geef deze code aan wie je wilt uitnodigen. Hij werkt één keer en is 7 dagen geldig.'),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(color: tegelKleurLicht(accent), borderRadius: BorderRadius.circular(14)),
              child: SelectableText(
                code,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 3, color: accent),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Met "Delen" stuur je de code samen met een link waarmee de webapp direct het juiste scherm opent.',
              style: TextStyle(fontSize: 12.5, color: gedempt),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: code));
              if (context.mounted) Navigator.pop(context);
              messenger.showSnackBar(const SnackBar(content: Text('Code gekopieerd.')));
            },
            child: const Text('Code kopiëren'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: accent),
            onPressed: () async {
              Navigator.pop(context);
              try {
                await SharePlus.instance.share(ShareParams(text: bericht));
              } catch (_) {
                await Clipboard.setData(ClipboardData(text: bericht));
                messenger.showSnackBar(const SnackBar(content: Text('Uitnodiging gekopieerd.')));
              }
            },
            child: const Text('Delen'),
          ),
        ],
      ),
    );
  }

  Future<void> _uitloggen(BuildContext context, SyncDienst sync) async {
    final zeker = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Uitloggen?'),
        content: const Text(
          'Je recepten blijven op dit apparaat staan, maar wijzigingen worden niet meer gesynchroniseerd.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuleren')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Uitloggen')),
        ],
      ),
    );
    if (zeker == true) await sync.uitloggen();
  }
}

/// Heel lichte tint van het accent, voor een statusblok.
Color tegelKleurLicht(Color accent) => Color.lerp(accent, Colors.white, 0.9)!;

class _Knop extends StatelessWidget {
  const _Knop({required this.tekst, required this.icoon, required this.accent, this.onTap, this.gevuld = false});
  final String tekst;
  final IconData icoon;
  final Color accent;
  final VoidCallback? onTap;
  final bool gevuld;

  @override
  Widget build(BuildContext context) {
    final vorm = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    if (gevuld) {
      return FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: accent, minimumSize: const Size.fromHeight(48), shape: vorm),
        onPressed: onTap,
        icon: Icon(icoon),
        label: Text(tekst),
      );
    }
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: accent,
        side: BorderSide(color: accent),
        minimumSize: const Size(0, 44),
        shape: vorm,
      ),
      onPressed: onTap,
      icon: Icon(icoon, size: 19),
      label: Text(tekst),
    );
  }
}
