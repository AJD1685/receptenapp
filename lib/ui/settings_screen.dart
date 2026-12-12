import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../theme.dart';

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
          const Text('Toevoegen en verwijderen komt in fase 3.', style: TextStyle(color: gedempt, fontSize: 13)),
          const SizedBox(height: 8),
          for (final c in state.hoofdcategorieen) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text(c.naam, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            for (final s in state.subcategorieenVan(c.id))
              Padding(
                padding: const EdgeInsets.only(left: 16, bottom: 4),
                child: Text('· ${s.naam}', style: const TextStyle(color: gedempt)),
              ),
          ],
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
          const Center(
            child: Text('Recepten · versie 0.2.0 (fase 2)', style: TextStyle(color: gedempt, fontSize: 12)),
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
