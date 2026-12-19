import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../theme.dart';
import 'categorie_icoon.dart';

const _rood = Color(0xFFB42318);

/// Categorieën en subcategorieën toevoegen, hernoemen, verwijderen en ordenen.
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final accent = state.accent;
    final hoofd = state.hoofdcategorieen;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8F9),
      appBar: AppBar(
        title: const Text('Categorieën', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        onPressed: () => _voegToe(context, state, null),
        icon: const Icon(Icons.add),
        label: const Text('Categorie'),
      ),
      body: ReorderableListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
        buildDefaultDragHandles: false,
        header: const Padding(
          padding: EdgeInsets.only(bottom: 10),
          child: Text(
            'Sleep een categorie aan het greepje om de volgorde op het beginscherm te veranderen. De bovenste twee staan daar als grote tegels.',
            style: TextStyle(color: gedempt, fontSize: 13),
          ),
        ),
        itemCount: hoofd.length,
        onReorderItem: (van, naar) {
          final ids = [for (final c in hoofd) c.id];
          ids.insert(naar, ids.removeAt(van));
          state.herschikCategorieen(ids);
        },
        itemBuilder: (context, i) {
          final c = hoofd[i];
          final subs = state.subcategorieenVan(c.id);
          return Padding(
            key: ValueKey(c.id),
            padding: const EdgeInsets.only(bottom: 10),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
                child: Column(
                  children: [
                    Row(
                      children: [
                        ReorderableDragStartListener(
                          index: i,
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.drag_indicator, color: Color(0xFFB0B8BF), semanticLabel: 'Verslepen'),
                          ),
                        ),
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(color: tegelKleur(accent), borderRadius: BorderRadius.circular(10)),
                          child: Center(
                            child: CategorieIcoon(categorieId: c.id, accent: accent, grootte: 32),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c.naam, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                              Text(
                                _aantal(state.aantalRecepten(c.id)),
                                style: const TextStyle(fontSize: 12.5, color: gedempt),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Opties voor ${c.naam}',
                          onSelected: (keuze) => switch (keuze) {
                            'naam' => _hernoem(context, state, c),
                            'sub' => _voegToe(context, state, c),
                            _ => _verwijder(context, state, c),
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(value: 'naam', child: Text('Naam wijzigen')),
                            const PopupMenuItem(value: 'sub', child: Text('Subcategorie toevoegen')),
                            PopupMenuItem(
                              value: 'weg',
                              enabled: hoofd.length > 1,
                              child: const Text('Verwijderen', style: TextStyle(color: _rood)),
                            ),
                          ],
                        ),
                      ],
                    ),
                    for (final s in subs)
                      Padding(
                        padding: const EdgeInsets.only(left: 94),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(text: s.naam),
                                    TextSpan(
                                      text: '  ${state.aantalRecepten(s.id)}',
                                      style: const TextStyle(color: gedempt, fontSize: 12.5),
                                    ),
                                  ],
                                ),
                                style: const TextStyle(fontSize: 14),
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: 'Opties voor ${s.naam}',
                              icon: const Icon(Icons.more_horiz, size: 20, color: gedempt),
                              onSelected: (keuze) =>
                                  keuze == 'naam' ? _hernoem(context, state, s) : _verwijder(context, state, s),
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'naam', child: Text('Naam wijzigen')),
                                PopupMenuItem(
                                  value: 'weg',
                                  child: Text('Verwijderen', style: TextStyle(color: _rood)),
                                ),
                              ],
                            ),
                          ],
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

  static String _aantal(int n) => n == 1 ? '1 recept' : '$n recepten';

  /// Namen die al bestaan naast deze (sub)categorie, in kleine letters.
  static Set<String> _bezet(AppState state, String? parentId, {String? behalve}) => {
    for (final c in state.categorieen)
      if (c.parentId == parentId && c.id != behalve) c.naam.toLowerCase(),
  };

  Future<void> _voegToe(BuildContext context, AppState state, Category? ouder) async {
    final naam = await naamDialoog(
      context,
      titel: ouder == null ? 'Nieuwe categorie' : 'Nieuwe subcategorie van ${ouder.naam}',
      bezet: _bezet(state, ouder?.id),
    );
    if (naam != null) await state.voegCategorieToe(naam, parentId: ouder?.id);
  }

  Future<void> _hernoem(BuildContext context, AppState state, Category c) async {
    final naam = await naamDialoog(
      context,
      titel: 'Naam wijzigen',
      begin: c.naam,
      bezet: _bezet(state, c.parentId, behalve: c.id),
    );
    if (naam != null) await state.hernoemCategorie(c.id, naam);
  }

  Future<void> _verwijder(BuildContext context, AppState state, Category c) async {
    final n = state.aantalRecepten(c.id);
    final anderen = [
      for (final h in state.hoofdcategorieen)
        if (h.id != c.id) h,
    ];
    String? doel = anderen.isEmpty ? null : anderen.first.id;
    final subs = state.subcategorieenVan(c.id);

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, zet) => AlertDialog(
          title: Text('"${c.naam}" verwijderen?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (subs.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text('De subcategorieën (${subs.map((s) => s.naam).join(', ')}) worden ook verwijderd.'),
                ),
              if (n == 0)
                const Text('Er staan geen recepten in.')
              else if (!c.isHoofdcategorie)
                Text('${_aantal(n)} blijven gewoon in ${state.categorie(c.parentId)?.naam ?? 'de hoofdcategorie'}.')
              else ...[
                Text('Waar moeten de ${_aantal(n)} heen?'),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: doel,
                  isExpanded: true,
                  decoration: const InputDecoration(isDense: true),
                  items: [for (final a in anderen) DropdownMenuItem(value: a.id, child: Text(a.naam))],
                  onChanged: (v) => zet(() => doel = v),
                ),
              ],
              const SizedBox(height: 10),
              const Text('Recepten worden nooit verwijderd.', style: TextStyle(color: gedempt, fontSize: 13)),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuleren')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: _rood),
              child: const Text('Verwijderen'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await state.verwijderCategorie(c.id, verplaatsNaar: doel);
  }
}

/// Vraagt een naam; weigert lege namen en namen die al bestaan.
Future<String?> naamDialoog(
  BuildContext context, {
  required String titel,
  String begin = '',
  Set<String> bezet = const {},
}) {
  final c = TextEditingController(text: begin);
  String? fout;
  return showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, zet) {
        void klaar() {
          final naam = c.text.trim();
          if (naam.isEmpty) return zet(() => fout = 'Vul een naam in');
          if (bezet.contains(naam.toLowerCase())) return zet(() => fout = 'Deze naam bestaat al');
          Navigator.pop(ctx, naam);
        }

        return AlertDialog(
          title: Text(titel),
          content: TextField(
            controller: c,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            onSubmitted: (_) => klaar(),
            onChanged: (_) {
              if (fout != null) zet(() => fout = null);
            },
            decoration: InputDecoration(hintText: 'Naam', errorText: fout),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuleren')),
            FilledButton(onPressed: klaar, child: const Text('Bewaren')),
          ],
        );
      },
    ),
  );
}
