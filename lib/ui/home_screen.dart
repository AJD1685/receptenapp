import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../theme.dart';
import 'recipe_detail_screen.dart' show datumTekst;
import 'backup_acties.dart';
import 'categorie_icoon.dart';
import 'category_screen.dart';
import 'recipe_edit_screen.dart';
import 'recipe_widgets.dart';
import 'scherm.dart';

/// De keuzes onder het plusje, met de fase waarin ze werken.
const _toevoegMenu = <(String, IconData, String)>[
  ('Nieuw recept', Icons.edit_note, ''),
  ('Importeer recept van website', Icons.language, 'fase 4'),
  ('Importeer van social media', Icons.share, 'fase 4'),
  ('Recept van foto scannen', Icons.photo_camera_outlined, 'fase 4'),
  ('Recept van pdf scannen', Icons.picture_as_pdf_outlined, 'fase 4'),
  ('Recept toevoegen vanuit tekst', Icons.notes, 'fase 4'),
];

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Deze categorieën staan als grote tegels bovenaan.
const _uitgelichtIds = {'hoofdgerecht', 'slowcooker'};

class _HomeScreenState extends State<HomeScreen> {
  final _zoek = TextEditingController();

  @override
  void dispose() {
    _zoek.dispose();
    super.dispose();
  }

  void _open(Category? categorie) =>
      Navigator.of(context)
          .push(scherm('Categorie: ${categorie?.naam ?? 'Alle'}', CategoryScreen(categorieId: categorie?.id)));

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final uitgelicht = [
      for (final c in state.hoofdcategorieen)
        if (_uitgelichtIds.contains(c.id)) c,
    ];
    final accent = state.accent;
    final term = _zoek.text.trim();

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: zacht(accent), borderRadius: BorderRadius.circular(11)),
                  child: Center(child: KoksmutsIcoon(accent: accent, grootte: 22)),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Recepten',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -0.4),
                  ),
                ),
                PopupMenuButton<int>(
                  tooltip: 'Recept toevoegen',
                  position: PopupMenuPosition.under,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  color: Colors.white,
                  onSelected: (i) {
                    final (naam, _, fase) = _toevoegMenu[i];
                    if (fase.isEmpty) {
                      Navigator.of(context).push(scherm('Nieuw recept', const RecipeEditScreen()));
                      return;
                    }
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(content: Text('"$naam" komt in $fase.')));
                  },
                  itemBuilder: (_) => [
                    for (var i = 0; i < _toevoegMenu.length; i++)
                      PopupMenuItem(
                        value: i,
                        child: Row(
                          children: [
                            Icon(_toevoegMenu[i].$2, color: accent, size: 20),
                            const SizedBox(width: 12),
                            Flexible(child: Text(_toevoegMenu[i].$1, overflow: TextOverflow.ellipsis)),
                          ],
                        ),
                      ),
                  ],
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(14)),
                    child: const Icon(Icons.add, color: Colors.white),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _zoek,
              onChanged: (_) => setState(() {}),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Zoek op naam, ingrediënt of soort…',
                prefixIcon: const Icon(Icons.search, color: gedempt),
                suffixIcon: term.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Wissen',
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(_zoek.clear),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            if (term.isNotEmpty) ...[
              Text(
                _resultaatKop(state.zoek(term).length, term),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              RecipeList(recepten: state.zoek(term), leegTekst: 'Geen recepten gevonden.'),
            ] else ...[
              if (state.backupHerinnering) _BackupHerinnering(state: state),
              Row(
                children: [
                  const Expanded(
                    child: Text('Categorieën', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  ),
                  // Alle recepten: altijd in beeld, rechts naast de kop.
                  Material(
                    color: accent,
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _open(null),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.menu_book_outlined, color: Colors.white, size: 18),
                            const SizedBox(width: 7),
                            Text(
                              'Alle recepten',
                              style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600),
                            ),
                            const Icon(Icons.chevron_right, color: Colors.white, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (uitgelicht.isNotEmpty) ...[
                // Hoofdgerecht en Slowcooker groot bovenaan; op een breed scherm rekken ze mee.
                LayoutBuilder(
                  builder: (context, maat) => SizedBox(
                    height: (maat.maxWidth * 0.44).clamp(140, 210).toDouble(),
                    child: Row(
                      children: [
                        for (final (i, c) in uitgelicht.indexed) ...[
                          if (i > 0) const SizedBox(width: 10),
                          Expanded(
                            child: _CategorieTegel(
                              naam: c.naam,
                              aantal: state.receptenIn(c.id).length,
                              categorieId: c.id,
                              accent: accent,
                              groot: true,
                              onTap: () => _open(c),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  child: Container(
                    height: 1.5,
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
              ],
              GridView.count(
                // Telefoon: 3 naast elkaar; op een breed scherm (webapp) meer, zodat de tegels niet enorm worden.
                crossAxisCount: math.max(3, (MediaQuery.sizeOf(context).width - 32) ~/ 190),
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.85,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  for (final c in state.hoofdcategorieen)
                    if (!uitgelicht.contains(c))
                      _CategorieTegel(
                        naam: c.naam,
                        aantal: state.receptenIn(c.id).length,
                        categorieId: c.id,
                        accent: accent,
                        onTap: () => _open(c),
                      ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _resultaatKop(int n, String term) => '$n ${n == 1 ? 'resultaat' : 'resultaten'} voor “$term”';
}

class _CategorieTegel extends StatelessWidget {
  const _CategorieTegel({
    required this.naam,
    required this.aantal,
    required this.categorieId,
    required this.accent,
    required this.onTap,
    this.groot = false,
  });

  final String naam;
  final int aantal;
  final String categorieId;
  final Color accent;
  final VoidCallback onTap;
  final bool groot;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: tegelKleur(accent),
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: LayoutBuilder(
                  builder: (_, maat) => CategorieIcoon(
                    categorieId: categorieId,
                    accent: accent,
                    // Telefoon: tot 66; op een groot scherm (webapp) groeit het icoon mee met de tegel.
                    grootte: groot
                        ? (maat.maxHeight - 14).clamp(50, 130).toDouble()
                        : (maat.maxHeight - 8).clamp(40, math.max(66.0, maat.maxWidth * 0.55)).toDouble(),
                  ),
                ),
              ),
            ),
            Container(
              height: groot ? 42 : 36,
              color: accent,
              padding: EdgeInsets.symmetric(horizontal: groot ? 12 : 9),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      naam,
                      softWrap: false,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white, fontSize: groot ? 15 : 12.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '$aantal',
                    style: TextStyle(color: Colors.white, fontSize: groot ? 15 : 12.5, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Herinnering om een back-up te maken (als die niet automatisch gaat).
class _BackupHerinnering extends StatelessWidget {
  const _BackupHerinnering({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final accent = state.accent;
    final laatste = state.laatsteBackup;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
      decoration: BoxDecoration(color: zacht(accent), borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.cloud_upload_outlined, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Tijd voor een back-up', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(
                      laatste == null
                          ? 'Bewaar je recepten veilig, bijvoorbeeld in Bestanden of OneDrive.'
                          : 'Je laatste back-up is van ${datumTekst(laatste)}.',
                      style: const TextStyle(fontSize: 13.5, color: inkt),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: state.herinnerLater, child: const Text('Later')),
              TextButton(
                onPressed: () => maakBackupBestand(context, state),
                child: const Text('Nu maken', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
