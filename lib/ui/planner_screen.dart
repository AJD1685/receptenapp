import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../theme.dart';
import 'datum.dart';
import 'kies_voor_mij.dart';
import 'recipe_detail_screen.dart';
import 'recipe_widgets.dart';
import 'scherm.dart';

/// Hoeveel dagen vooruit de planner laat zien.
const plannerDagen = 14;

/// Tabblad "Planner": per dag de geplande recepten, twee weken vooruit.
/// (Boodschappenlijst per dag volgt in fase 5.)
class PlannerScreen extends StatelessWidget {
  const PlannerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final accent = state.accent;
    final vandaag = alleenDag(DateTime.now());
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8F9),
      appBar: AppBar(
        title: const Text('Weekplanner', style: TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(backgroundColor: zacht(accent), foregroundColor: accent),
              onPressed: () => kiesVoorMij(context),
              icon: const Icon(Icons.casino_outlined, size: 20),
              label: const Text('Kies voor mij'),
            ),
          ),
        ],
      ),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: plannerDagen,
        itemBuilder: (context, i) {
          final dag = DateTime(vandaag.year, vandaag.month, vandaag.day + i);
          final (hoofd, datum) = dagLabel(dag, vandaag);
          final gepland = state.geplandOp(dag);
          final weekend = dag.weekday >= DateTime.saturday;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              // Zaterdag en zondag springen er net even uit met een licht kleurtje.
              color: weekend ? Color.lerp(Colors.white, accent, 0.09) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          hoofd,
                          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: i == 0 ? accent : inkt),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(datum, style: const TextStyle(color: gedempt, fontSize: 13)),
                        ),
                        IconButton(
                          tooltip: 'Laat de app kiezen voor $hoofd',
                          icon: Icon(Icons.casino_outlined, color: accent),
                          onPressed: () => kiesVoorMij(context, dag: dag),
                        ),
                        IconButton(
                          tooltip: 'Recept toevoegen op $hoofd',
                          icon: Icon(Icons.add_circle_outline, color: accent),
                          onPressed: () => _kiesRecept(context, state, dag),
                        ),
                      ],
                    ),
                    if (gepland.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 4),
                        child: Text('Nog niets gepland', style: TextStyle(color: gedempt, fontSize: 13)),
                      ),
                    for (final r in gepland)
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () =>
                            Navigator.of(context).push(scherm('Recept: ${r.naam}', RecipeDetailScreen(receptId: r.id))),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              ReceptMiniatuur(recept: r, accent: accent, foto: state.foto(r.id), grootte: 40),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  r.naam,
                                  style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                              IconButton(
                                tooltip: '${r.naam} weghalen',
                                icon: const Icon(Icons.close, size: 20, color: gedempt),
                                onPressed: () => state.haalUitPlanner(dag, r.id),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _kiesRecept(BuildContext context, AppState state, DateTime dag) async {
    final recept = await showModalBottomSheet<Recipe>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _ReceptKiezer(titel: 'Recept voor ${dagVolledig(dag)}'),
    );
    if (recept != null) await state.zetInPlanner(dag, recept.id);
  }
}

class _ReceptKiezer extends StatefulWidget {
  const _ReceptKiezer({required this.titel});
  final String titel;

  @override
  State<_ReceptKiezer> createState() => _ReceptKiezerState();
}

class _ReceptKiezerState extends State<_ReceptKiezer> {
  String _term = '';

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final lijst = _term.trim().isEmpty ? state.recepten : state.zoek(_term);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(widget.titel, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                TextField(
                  onChanged: (t) => setState(() => _term = t),
                  decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Zoek een recept'),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
              children: [
                if (lijst.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(
                      child: Text('Geen recepten gevonden', style: TextStyle(color: gedempt)),
                    ),
                  ),
                for (final r in lijst)
                  ListTile(
                    leading: ReceptMiniatuur(recept: r, accent: state.accent, foto: state.foto(r.id), grootte: 42),
                    title: Text(r.naam, style: const TextStyle(fontWeight: FontWeight.w600)),
                    onTap: () => Navigator.pop(context, r),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Vanuit een recept: vraag op welke dag het in de planner moet.
Future<void> zetReceptInPlanner(BuildContext context, Recipe recept) async {
  final state = context.read<AppState>();
  final vandaag = alleenDag(DateTime.now());
  final dag = await showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
            child: Text(
              'Op welke dag?',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              semanticsLabel: 'Op welke dag wil je ${recept.naam} plannen?',
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Text(recept.naam, style: const TextStyle(color: gedempt)),
          ),
          for (var i = 0; i < plannerDagen; i++)
            Builder(
              builder: (ctx) {
                final d = DateTime(vandaag.year, vandaag.month, vandaag.day + i);
                final (hoofd, datum) = dagLabel(d, vandaag);
                final al = state.geplandOp(d);
                final staatEr = al.any((r) => r.id == recept.id);
                return ListTile(
                  enabled: !staatEr,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  title: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: hoofd,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(
                          text: '  $datum',
                          style: const TextStyle(color: gedempt, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  subtitle: al.isEmpty
                      ? null
                      : Text(al.map((r) => r.naam).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: staatEr
                      ? Icon(Icons.check_circle, color: state.accent)
                      : Icon(Icons.add, color: state.accent),
                  onTap: () => Navigator.pop(ctx, d),
                );
              },
            ),
        ],
      ),
    ),
  );
  if (dag == null) return;
  await state.zetInPlanner(dag, recept.id);
  if (context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('${recept.naam} staat op ${dagVolledig(dag)}.')));
  }
}
