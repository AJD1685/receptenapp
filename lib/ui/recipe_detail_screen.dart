import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../theme.dart';

/// Eenvoudige weergave van een recept. Het volledige gerechtscherm
/// (foto, personen +/–, zwevende knoppen) komt in fase 2.
class RecipeDetailScreen extends StatelessWidget {
  const RecipeDetailScreen({super.key, required this.receptId});
  final String receptId;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final recept = state.recepten.where((r) => r.id == receptId).firstOrNull;
    if (recept == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Recept niet gevonden.')));
    }
    final accent = state.accent;
    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: recept.favoriet ? 'Geen favoriet meer' : 'Favoriet',
            icon: Icon(recept.favoriet ? Icons.star : Icons.star_border, color: accent),
            onPressed: () => state.bewaar(recept.copyWith(favoriet: !recept.favoriet)),
          ),
          IconButton(
            tooltip: 'Verwijderen',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Recept verwijderen?'),
                  content: Text('"${recept.naam}" wordt definitief verwijderd.'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuleren')),
                    TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Verwijderen')),
                  ],
                ),
              );
              if (ok == true && context.mounted) {
                await state.verwijder(recept.id);
                if (context.mounted) Navigator.of(context).pop();
              }
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          Text(recept.naam, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.5)),
          const SizedBox(height: 8),
          Text(
            '${recept.personen} personen · ${tijdTekst(recept.totaleTijd)}',
            style: const TextStyle(color: gedempt),
          ),
          const SizedBox(height: 20),
          const Text('Ingrediënten', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          for (final i in recept.ingredienten)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 96,
                    child: Text(_hoeveelheid(i),
                        style: TextStyle(fontWeight: FontWeight.w700, color: accent)),
                  ),
                  Expanded(child: Text(i.naam)),
                ],
              ),
            ),
          const SizedBox(height: 20),
          const Text('Bereiding', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          for (var s = 0; s < recept.stappen.length; s++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('${s + 1}. ${recept.stappen[s]}', style: const TextStyle(height: 1.5)),
            ),
          if (recept.lekkerErbij.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Lekker erbij: ${recept.lekkerErbij}', style: const TextStyle(color: gedempt)),
          ],
          if (recept.bron.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Bron: ${recept.bron}', style: const TextStyle(color: gedempt, fontSize: 13)),
          ],
        ],
      ),
    );
  }

  static String _hoeveelheid(Ingredient i) {
    final h = i.hoeveelheid;
    if (h == null) return '';
    final getal = h == h.roundToDouble() ? h.toInt().toString() : h.toString().replaceAll('.', ',');
    return i.eenheid.isEmpty ? getal : '$getal ${i.eenheid}';
  }
}
