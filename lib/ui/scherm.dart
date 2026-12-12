import 'package:material_ui/material_ui.dart';

/// Een nieuw scherm met een naam, zodat feedback kan zeggen waar hij vandaan komt.
MaterialPageRoute<T> scherm<T>(String naam, Widget pagina) => MaterialPageRoute<T>(
  settings: RouteSettings(name: naam),
  builder: (_) => pagina,
);

/// Houdt bij welke schermen in een tabblad open staan.
class SchermVolger extends NavigatorObserver {
  final _namen = <Route<dynamic>, String?>{};
  final _stapel = <Route<dynamic>>[];

  /// Naam van het bovenste scherm (null = het beginscherm van het tabblad).
  String? get bovenste {
    for (final r in _stapel.reversed) {
      final n = _namen[r];
      if (n != null) return n;
    }
    return null;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! PageRoute) return;
    _stapel.add(route);
    _namen[route] = route.settings.name;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _weg(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _weg(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute != null) _weg(oldRoute);
    if (newRoute != null) didPush(newRoute, null);
  }

  void _weg(Route<dynamic> route) {
    _stapel.remove(route);
    _namen.remove(route);
  }
}
