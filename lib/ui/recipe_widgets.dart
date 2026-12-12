import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../theme.dart';
import 'categorie_icoon.dart';
import 'recipe_detail_screen.dart';
import 'scherm.dart';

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
          onTap: () =>
              Navigator.of(context).push(scherm('Recept: ${recept.naam}', RecipeDetailScreen(receptId: recept.id))),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ReceptMiniatuur(recept: recept, accent: accent, foto: state.foto(recept.id)),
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
        child: Center(
          child: Text(leegTekst, style: const TextStyle(color: gedempt)),
        ),
      );
    }
    return Column(children: [for (final r in recepten) RecipeTile(recept: r)]);
  }
}

/// Fotootje van het recept, of het plaatje van de categorie.
class ReceptMiniatuur extends StatelessWidget {
  const ReceptMiniatuur({super.key, required this.recept, required this.accent, required this.foto, this.grootte = 56});
  final Recipe recept;
  final Color accent;
  final Uint8List? foto;
  final double grootte;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return Container(
      width: grootte,
      height: grootte,
      decoration: BoxDecoration(color: tegelKleur(accent), borderRadius: BorderRadius.circular(12)),
      clipBehavior: Clip.antiAlias,
      child: foto != null
          ? Image.memory(foto!, fit: BoxFit.cover, cacheWidth: (grootte * dpr).round(), gaplessPlayback: true)
          : Center(
              child: CategorieIcoon(categorieId: recept.categorieId, accent: accent, grootte: grootte * 0.7),
            ),
    );
  }
}
