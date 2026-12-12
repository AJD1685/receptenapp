import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'categorie_svg.dart';

/// Getekend categorie-plaatje in vijf tinten van de accentkleur.
/// Onbekende (zelf toegevoegde) categorieën krijgen het bord met bestek.
class CategorieIcoon extends StatelessWidget {
  const CategorieIcoon({super.key, required this.categorieId, required this.accent, this.grootte = 66});

  /// Id van de categorie, of 'alle' voor het kookboek.
  final String categorieId;
  final Color accent;
  final double grootte;

  static bool heeftEigenIcoon(String id) => categorieSvg.containsKey(id);

  @override
  Widget build(BuildContext context) {
    final tekening = categorieSvg[categorieId] ?? categorieSvg['hoofdgerecht']!;
    final kleuren = {
      'm': accent,
      'd': Color.lerp(accent, const Color(0xFF000000), 0.28)!,
      's': Color.lerp(accent, const Color(0xFFFFFFFF), 0.4)!,
      'l': Color.lerp(accent, const Color(0xFFFFFFFF), 0.72)!,
    };
    final svg = tekening.replaceAllMapped(RegExp(r'\{(\w)\}'), (m) => _hex(kleuren[m[1]]!));
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">$svg</svg>',
      width: grootte,
      height: grootte,
    );
  }

  static String _hex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
}

/// Tegelachtergrond: accent heel licht gemengd met wit.
Color tegelKleur(Color accent) => Color.lerp(accent, const Color(0xFFFFFFFF), 0.88)!;
