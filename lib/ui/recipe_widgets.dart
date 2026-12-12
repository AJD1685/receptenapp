import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../theme.dart';
import 'recipe_detail_screen.dart';

/// Eén regel in een receptenlijst.
class RecipeTile extends StatelessWidget {
  const RecipeTile({super.key, required this.recept});
  final Recipe recept;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final accent = state.accent;
    final meta = [
      state.categorie(recept.categorieId)?.naam,
      state.categorie(recept.subcategorieId)?.naam,
      if (recept.totaleTijd > 0) tijdTekst(recept.totaleTijd),
    ].whereType<String>().join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: lijn),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => RecipeDetailScreen(receptId: recept.id)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: zacht(accent), borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    recept.naam.isEmpty ? '?' : recept.naam.characters.first.toUpperCase(),
                    style: TextStyle(color: accent, fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(recept.naam, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      if (meta.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(meta, style: const TextStyle(fontSize: 13, color: gedempt)),
                      ],
                    ],
                  ),
                ),
                if (recept.favoriet) Icon(Icons.star, size: 18, color: accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Lijst met recepten, of een melding als die leeg is.
class RecipeList extends StatelessWidget {
  const RecipeList({super.key, required this.recepten, this.leegTekst = 'Nog geen recepten.'});
  final List<Recipe> recepten;
  final String leegTekst;

  @override
  Widget build(BuildContext context) {
    if (recepten.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Center(child: Text(leegTekst, style: const TextStyle(color: gedempt))),
      );
    }
    return Column(children: [for (final r in recepten) RecipeTile(recept: r)]);
  }
}
