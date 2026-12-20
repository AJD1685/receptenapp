import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/backup_map.dart';
import '../theme.dart';
import '../versie.dart';
import 'backup_acties.dart';
import 'beginscherm_knop.dart';
import 'categories_screen.dart';
import 'recipe_detail_screen.dart' show datumTekst;
import 'scherm.dart';
import 'sync_instellingen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final accent = state.accent;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Instellingen', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          if (beginschermKnopTonen) ...[const _Kop('Op je beginscherm'), BeginschermKnop(accent: accent)],
          const _Kop('Accentkleur'),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (var i = 0; i < accentKleuren.length; i++)
                Semantics(
                  button: true,
                  selected: i == state.accentIndex,
                  label: accentKleuren[i].naam,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => state.kiesAccent(i),
                    child: Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: accentKleuren[i].kleur,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: i == state.accentIndex ? inkt : Colors.transparent,
                          width: 3,
                          strokeAlign: BorderSide.strokeAlignOutside,
                        ),
                      ),
                      child: i == state.accentIndex ? const Icon(Icons.check, color: Colors.white) : null,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(accentKleuren[state.accentIndex].naam, style: const TextStyle(color: gedempt)),
          const _Kop('Categorieën'),
          _Tegel(
            icoon: Icons.category_outlined,
            titel: 'Categorieën beheren',
            ondertitel:
                '${state.hoofdcategorieen.length} categorieën, '
                '${state.categorieen.length - state.hoofdcategorieen.length} subcategorieën',
            accent: accent,
            onTap: () => Navigator.of(context).push(scherm('Categorieën beheren', const CategoriesScreen())),
          ),
          const _Kop('Synchroniseren'),
          const SyncInstellingen(),
          const _Kop('Back-up'),
          Text(
            state.laatsteBackup == null
                ? 'Je hebt nog geen back-up gemaakt.'
                : 'Laatste back-up: ${datumTekst(state.laatsteBackup!)} om ${_tijd(state.laatsteBackup!)}.',
            style: const TextStyle(color: gedempt, fontSize: 13.5),
          ),
          const SizedBox(height: 4),
          const Text(
            'Eén bestand met al je recepten, foto’s, categorieën en instellingen. '
            'Bewaar het bijvoorbeeld in OneDrive, in de map Back-ups recepten.',
            style: TextStyle(color: gedempt, fontSize: 13.5),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.save_alt),
                  label: const Text('Back-up maken'),
                  onPressed: () => maakBackupBestand(context, state),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: accent,
                    side: BorderSide(color: accent),
                    minimumSize: const Size.fromHeight(48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.settings_backup_restore),
                  label: const Text('Terugzetten'),
                  onPressed: () => zetBackupBestandTerug(context, state),
                ),
              ),
            ],
          ),
          if (automatischeBackupMogelijk) ...[
            const SizedBox(height: 14),
            _Tegel(
              icoon: Icons.event_repeat,
              titel: state.backupMap == null ? 'Elke maand automatisch' : 'Elke maand automatisch: aan',
              ondertitel: state.backupMap == null
                  ? 'Kies één keer een map; de laatste 2 back-ups blijven bewaard.'
                  : 'In map ${state.backupMapNaam ?? '?'}. De laatste 2 blijven bewaard.',
              accent: accent,
              onTap: () => kiesBackupMap(context, state),
            ),
            if (state.backupMap != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => stopAutomatischeBackup(context, state),
                  child: const Text('Automatische back-up uitzetten'),
                ),
              ),
          ],
          const _Kop('Foto’s'),
          const Text(
            'Nieuwe recepten krijgen automatisch een passende foto van Pixabay. '
            'Hier zoek je in één keer foto’s voor alle recepten die er nog geen hebben.',
            style: TextStyle(color: gedempt, fontSize: 13.5),
          ),
          const SizedBox(height: 12),
          _FotosZoekenKnop(accent: accent),
          const _Kop('Testen'),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: accent,
              side: BorderSide(color: accent),
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            icon: const Icon(Icons.library_add_outlined),
            label: const Text('Voorbeeldrecepten toevoegen'),
            onPressed: () async {
              final n = await state.voegVoorbeeldenToe();
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(n == 0 ? 'De voorbeeldrecepten staan er al.' : '$n voorbeeldrecepten toegevoegd.'),
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          Center(
            child: Text('Recepten · versie $appVersie', style: TextStyle(color: gedempt, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _Kop extends StatelessWidget {
  const _Kop(this.tekst);
  final String tekst;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 10),
    child: Text(tekst, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
  );
}

String _tijd(DateTime d) => '${d.hour}:${'${d.minute}'.padLeft(2, '0')}';

class _Tegel extends StatelessWidget {
  const _Tegel({
    required this.icoon,
    required this.titel,
    required this.ondertitel,
    required this.accent,
    required this.onTap,
  });
  final IconData icoon;
  final String titel;
  final String ondertitel;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: lijn),
    ),
    clipBehavior: Clip.antiAlias,
    child: ListTile(
      onTap: onTap,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: zacht(accent), borderRadius: BorderRadius.circular(10)),
        child: Icon(icoon, color: accent),
      ),
      title: Text(titel, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(ondertitel, style: const TextStyle(color: gedempt, fontSize: 13)),
      trailing: const Icon(Icons.chevron_right, color: gedempt),
    ),
  );
}

class _FotosZoekenKnop extends StatefulWidget {
  const _FotosZoekenKnop({required this.accent});
  final Color accent;

  @override
  State<_FotosZoekenKnop> createState() => _FotosZoekenKnopState();
}

class _FotosZoekenKnopState extends State<_FotosZoekenKnop> {
  String? _voortgang;

  Future<void> _start() async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _voortgang = 'Bezig…');
    final n = await state.zoekFotosVoorAlle(
      voortgang: (klaar, totaal) {
        if (mounted) setState(() => _voortgang = 'Bezig: $klaar van $totaal');
      },
    );
    if (mounted) setState(() => _voortgang = null);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(n == 0 ? 'Geen nieuwe foto’s gevonden.' : '$n foto’s toegevoegd.')));
  }

  @override
  Widget build(BuildContext context) {
    final zonder = context.select<AppState, int>((s) => s.recepten.where((r) => s.foto(r.id) == null).length);
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: widget.accent,
        side: BorderSide(color: widget.accent),
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: _voortgang == null
          ? const Icon(Icons.image_search)
          : const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
      label: Text(
        _voortgang ??
            (zonder == 0 ? 'Alle recepten hebben een foto' : 'Foto’s zoeken voor $zonder recepten zonder foto'),
      ),
      onPressed: _voortgang != null || zonder == 0 ? null : _start,
    );
  }
}
