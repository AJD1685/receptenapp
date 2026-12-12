/// Kleuren en thema van de app.
library;

import 'package:material_ui/material_ui.dart';

class AccentKleur {
  const AccentKleur(this.naam, this.kleur);
  final String naam;
  final Color kleur;
}

/// De 8 accentkleuren om uit te kiezen; de eerste (Teal) is de standaard.
const accentKleuren = <AccentKleur>[
  AccentKleur('Teal', Color(0xFF0E7C7B)),
  AccentKleur('Oceaanblauw', Color(0xFF1D63B8)),
  AccentKleur('Indigo', Color(0xFF4F46E5)),
  AccentKleur('Bosgroen', Color(0xFF2E7D4F)),
  AccentKleur('Terracotta', Color(0xFFC2410C)),
  AccentKleur('Framboos', Color(0xFFBE185D)),
  AccentKleur('Aubergine', Color(0xFF7E3AA8)),
  AccentKleur('Grafiet', Color(0xFF374151)),
];

const inkt = Color(0xFF1B1F23);
const gedempt = Color(0xFF5F6B76);
const lijn = Color(0xFFE3E7EA);
const vlak = Color(0xFFF5F7F8);

/// Lichte tint van de accentkleur, voor achtergronden van tegels en chips.
Color zacht(Color accent) => accent.withValues(alpha: 0.12);

ThemeData bouwThema(Color accent) {
  final scheme = ColorScheme.fromSeed(seedColor: accent).copyWith(
    primary: accent,
    onPrimary: Colors.white,
    surface: Colors.white,
    onSurface: inkt,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.white,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      foregroundColor: inkt,
      elevation: 0,
      scrolledUnderElevation: 0.5,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      indicatorColor: zacht(accent),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
          color: states.contains(WidgetState.selected) ? accent : gedempt,
        ),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(color: states.contains(WidgetState.selected) ? accent : gedempt),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: vlak,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: lijn),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: lijn),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: accent, width: 1.5),
      ),
    ),
    chipTheme: ChipThemeData(
      side: BorderSide.none,
      shape: const StadiumBorder(),
      backgroundColor: const Color(0xFFF1F3F4),
      selectedColor: accent,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600),
    ),
  );
}
