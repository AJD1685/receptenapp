import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import 'recipe_edit_screen.dart';
import 'recipe_widgets.dart';

/// Recepten van één categorie, met subcategorieën als keuzechips.
/// Zonder categorie-id toont het alle recepten.
class CategoryScreen extends StatefulWidget {
  const CategoryScreen({super.key, required this.categorieId});
  final String? categorieId;

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  String? _sub;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final id = widget.categorieId;
    final titel = id == null ? 'Alle recepten' : state.categorie(id)?.naam ?? 'Recepten';
    final subs = id == null ? const [] : state.subcategorieenVan(id);
    final recepten = id == null ? state.recepten : state.receptenIn(id, subcategorieId: _sub);

    return Scaffold(
      floatingActionButton: FloatingActionButton(
        tooltip: 'Nieuw recept',
        backgroundColor: state.accent,
        foregroundColor: Colors.white,
        onPressed: () =>
            Navigator.of(context).push(MaterialPageRoute(builder: (_) => RecipeEditScreen(categorieId: id))),
        child: const Icon(Icons.add),
      ),
      appBar: AppBar(
        title: Text(titel, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        children: [
          if (subs.isNotEmpty) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _chip('Alle', _sub == null, () => setState(() => _sub = null)),
                  for (final s in subs) _chip(s.naam, _sub == s.id, () => setState(() => _sub = s.id)),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          RecipeList(recepten: recepten, leegTekst: 'Nog geen recepten in deze categorie.'),
        ],
      ),
    );
  }

  Widget _chip(String label, bool gekozen, VoidCallback onTap) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: gekozen,
      showCheckmark: false,
      labelStyle: TextStyle(color: gekozen ? Colors.white : const Color(0xFF3D4750), fontWeight: FontWeight.w600),
      onSelected: (_) => onTap(),
    ),
  );
}
