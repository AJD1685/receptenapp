import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'categorie_svg.dart';

/// Getekend categorie-plaatje in vijf tinten van de accentkleur.
/// Zelf toegevoegde categorieën krijgen gekruist bestek.
class CategorieIcoon extends StatelessWidget {
  const CategorieIcoon({super.key, required this.categorieId, required this.accent, this.grootte = 66});

  /// Id van de categorie, of 'alle' voor het kookboek.
  final String categorieId;
  final Color accent;
  final double grootte;

  static bool heeftEigenIcoon(String id) => categorieSvg.containsKey(id);

  @override
  Widget build(BuildContext context) {
    final tekening = categorieSvg[categorieId] ?? categorieSvg['standaard']!;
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

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
}

/// De koksmuts uit het app-icoon, in de accentkleur (voor in de kop van het beginscherm).
class KoksmutsIcoon extends StatelessWidget {
  const KoksmutsIcoon({super.key, required this.accent, this.grootte = 22});

  final Color accent;
  final double grootte;

  @override
  Widget build(BuildContext context) =>
      SvgPicture.string(_koksmuts.replaceAll('{m}', CategorieIcoon._hex(accent)), width: grootte, height: grootte);
}

const _koksmuts =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="30 24 48 58"><path d="M30 46a11 11 0 1 0 22 0a11 11 0 1 0 -22 0zM40.5 40a13.5 13.5 0 1 0 27 0a13.5 13.5 0 1 0 -27 0zM56 46a11 11 0 1 0 22 0a11 11 0 1 0 -22 0zM38 46v21h32V46z" fill="{m}"/><path d="M37 70h34a3 3 0 0 1 3 3v3a3 3 0 0 1-3 3H37a3 3 0 0 1-3-3v-3a3 3 0 0 1 3-3z" fill="{m}"/><path d="M46 56v6M54 55v7M62 56v6" fill="none" stroke="#FFFFFF" stroke-width="3.4" stroke-linecap="round"/></svg>';

/// Tegelachtergrond: accent heel licht gemengd met wit.
Color tegelKleur(Color accent) => Color.lerp(accent, const Color(0xFFFFFFFF), 0.88)!;
