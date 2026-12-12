import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../theme.dart';
import 'recipe_widgets.dart';

/// Tabblad "Favorieten": de recepten met een ster.
class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final favorieten = [
      for (final r in state.recepten)
        if (r.favoriet) r,
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Favorieten', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: favorieten.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: zacht(state.accent),
                      child: Icon(Icons.star_border, size: 34, color: state.accent),
                    ),
                    const SizedBox(height: 16),
                    const Text('Nog geen favorieten', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    const Text(
                      'Tik op het sterretje bovenin een recept, dan komt het hier te staan.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: gedempt),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [RecipeList(recepten: favorieten)],
            ),
    );
  }
}
