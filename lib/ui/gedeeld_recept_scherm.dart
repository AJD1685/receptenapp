import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/delen.dart';
import '../data/hoeveelheid.dart';
import '../theme.dart';
import 'recipe_edit_screen.dart';
import 'scherm.dart';

/// Een recept dat iemand via een link gedeeld heeft: lezen, en met één knop
/// toevoegen aan de eigen recepten.
class GedeeldReceptScherm extends StatefulWidget {
  const GedeeldReceptScherm({super.key, required this.link});
  final DeelLink link;

  @override
  State<GedeeldReceptScherm> createState() => _GedeeldReceptSchermState();
}

class _GedeeldReceptSchermState extends State<GedeeldReceptScherm> {
  late Future<GedeeldRecept> _laden = haalGedeeldRecept(widget.link);
  int? _personen;

  Future<void> _voegToe(GedeeldRecept g) async {
    final state = context.read<AppState>();
    final recept = g.metCategorieUit(state.categorieen);
    await Navigator.of(context)
        .push(scherm<void>('Recept controleren', RecipeEditScreen(voorstel: recept, voorstelFoto: g.foto)));
    if (!mounted || !state.recepten.any((r) => r.id == recept.id)) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('"${recept.naam}" staat nu bij je recepten.')));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.watch<AppState>().accent;
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8F9),
      appBar: AppBar(
        title: const Text('Gedeeld recept', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: FutureBuilder<GedeeldRecept>(
        future: _laden,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.link_off, size: 48, color: gedempt),
                    const SizedBox(height: 12),
                    Text(
                      s.error is NietGedeeld
                          ? 'Dit recept is niet (meer) gedeeld.'
                          : 'Het recept kon niet worden opgehaald. Heb je internet?',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                    if (s.error is! NietGedeeld) ...[
                      const SizedBox(height: 16),
                      OutlinedButton(
                        onPressed: () => setState(() => _laden = haalGedeeldRecept(widget.link)),
                        child: const Text('Opnieuw proberen'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }
          return _inhoud(s.data!, accent);
        },
      ),
    );
  }

  Widget _inhoud(GedeeldRecept g, Color accent) {
    final r = g.recept;
    final personen = _personen ?? r.personen;
    final factor = r.personen == 0 ? 1.0 : personen / r.personen;
    const kop = TextStyle(fontSize: 18, fontWeight: FontWeight.w700);
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (g.foto != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 16 / 10,
                    child: Image.memory(g.foto!, fit: BoxFit.cover),
                  ),
                ),
              const SizedBox(height: 16),
              Text(r.naam, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              if (r.totaleTijd > 0) ...[
                const SizedBox(height: 4),
                Text(tijdTekst(r.totaleTijd), style: const TextStyle(color: gedempt, fontSize: 14)),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  const Text('Personen', style: TextStyle(color: gedempt, fontSize: 15)),
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: personen > 1 ? () => setState(() => _personen = personen - 1) : null,
                    icon: const Icon(Icons.remove_circle_outline),
                    tooltip: 'Minder personen',
                  ),
                  Text('$personen', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                  IconButton(
                    onPressed: () => setState(() => _personen = personen + 1),
                    icon: const Icon(Icons.add_circle_outline),
                    tooltip: 'Meer personen',
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _Kaart(
                children: [
                  const Text('Ingrediënten', style: kop),
                  const SizedBox(height: 6),
                  for (final i in r.ingredienten)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 96,
                            child: Text(
                              hoeveelheidTekst(i, factor),
                              style: TextStyle(color: accent, fontWeight: FontWeight.w600, fontSize: 15),
                            ),
                          ),
                          Expanded(child: Text(i.naam, style: const TextStyle(fontSize: 15))),
                        ],
                      ),
                    ),
                ],
              ),
              if (r.stappen.isNotEmpty)
                _Kaart(
                  children: [
                    const Text('Bereiding', style: kop),
                    const SizedBox(height: 8),
                    for (final (n, stap) in r.stappen.indexed)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 28,
                              child: Text(
                                '${n + 1}.',
                                style: TextStyle(color: accent, fontWeight: FontWeight.w700, fontSize: 15),
                              ),
                            ),
                            Expanded(child: Text(stap, style: const TextStyle(fontSize: 15, height: 1.4))),
                          ],
                        ),
                      ),
                  ],
                ),
              if (r.lekkerErbij.isNotEmpty)
                _Kaart(
                  children: [
                    const Text('Lekker erbij', style: kop),
                    const SizedBox(height: 6),
                    Text(r.lekkerErbij, style: const TextStyle(fontSize: 15)),
                  ],
                ),
              if (r.bron.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('Bron: ${r.bron}', style: const TextStyle(color: gedempt, fontSize: 13)),
                ),
            ],
          ),
        ),
        Material(
          color: Colors.white,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _voegToe(g),
                  style: FilledButton.styleFrom(backgroundColor: accent, minimumSize: const Size(0, 50)),
                  icon: const Icon(Icons.add),
                  label: const Text(
                    'Toevoegen aan mijn recepten',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Kaart extends StatelessWidget {
  const _Kaart({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.fromLTRB(16, 12, 8, 14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
  );
}
