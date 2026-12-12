import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import 'recipe_widgets.dart';

/// Tabblad "Recepten": alle recepten op alfabet.
class RecipesScreen extends StatelessWidget {
  const RecipesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final recepten = context.watch<AppState>().recepten;
    return Scaffold(
      appBar: AppBar(
        title: Text('Recepten (${recepten.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          RecipeList(
            recepten: recepten,
            leegTekst: 'Nog geen recepten. Voeg voorbeelden toe via Instellingen.',
          ),
        ],
      ),
    );
  }
}
