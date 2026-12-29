import 'package:material_ui/material_ui.dart';

import 'importeer_scherm.dart';
import 'recipe_edit_screen.dart';
import 'scherm.dart';

/// De keuzes onder een plusje: zelf typen of importeren.
const _keuzes = <(String, IconData, ImportSoort?)>[
  ('Nieuw recept', Icons.edit_note, null),
  ('Van een website of social media', Icons.language, ImportSoort.link),
  ('Tekst plakken', Icons.notes, ImportSoort.tekst),
  ('Foto van een recept', Icons.photo_camera_outlined, ImportSoort.foto),
  ('PDF', Icons.picture_as_pdf_outlined, ImportSoort.pdf),
];

/// Het plusje om een recept toe te voegen, met alle importopties.
/// Vanuit een categorie ([doel]) komt het recept in die categorie.
class ToevoegKnop extends StatelessWidget {
  const ToevoegKnop({super.key, required this.accent, this.doel, this.zwevend = false});
  final Color accent;
  final ImportDoel? doel;

  /// Rechtsonder zwevend boven een lijst (anders: vlak, in een kop).
  final bool zwevend;

  @override
  Widget build(BuildContext context) {
    final maat = zwevend ? 56.0 : 44.0;
    return PopupMenuButton<int>(
      tooltip: 'Recept toevoegen',
      position: zwevend ? PopupMenuPosition.over : PopupMenuPosition.under,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: Colors.white,
      onSelected: (i) {
        final soort = _keuzes[i].$3;
        if (soort == null) {
          Navigator.of(context).push(
            scherm(
              'Nieuw recept',
              RecipeEditScreen(categorieId: doel?.categorieId, subcategorieId: doel?.subcategorieId),
            ),
          );
        } else {
          startImport(context, soort, doel: doel);
        }
      },
      itemBuilder: (_) => [
        for (final (i, (tekst, icoon, _)) in _keuzes.indexed)
          PopupMenuItem(
            value: i,
            child: Row(
              children: [
                Icon(icoon, color: accent, size: 20),
                const SizedBox(width: 12),
                Flexible(child: Text(tekst, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
      ],
      child: Material(
        color: accent,
        elevation: zwevend ? 6 : 0,
        borderRadius: BorderRadius.circular(zwevend ? 16 : 14),
        child: SizedBox(
          width: maat,
          height: maat,
          child: const Icon(Icons.add, color: Colors.white),
        ),
      ),
    );
  }
}
