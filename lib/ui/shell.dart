import 'package:material_ui/material_ui.dart';

import 'home_screen.dart';
import 'placeholder_screen.dart';
import 'recipes_screen.dart';
import 'settings_screen.dart';

/// Het hoofdscherm met de navigatiebalk onderin.
/// Elk tabblad heeft een eigen navigatiestapel, zodat de balk altijd zichtbaar blijft
/// en "Start" je overal vandaan terugbrengt naar het beginscherm.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _tab = 0;
  final _navigators = List.generate(5, (_) => GlobalKey<NavigatorState>());

  static const _paginas = <Widget>[
    HomeScreen(),
    RecipesScreen(),
    PlaceholderScreen(titel: 'Weekplanner', icoon: Icons.calendar_month_outlined, fase: 'fase 5'),
    PlaceholderScreen(titel: 'Boodschappen', icoon: Icons.checklist, fase: 'fase 5'),
    SettingsScreen(),
  ];

  void _kies(int index) {
    if (index == _tab) {
      // Nogmaals op het actieve tabblad tikken: terug naar het begin daarvan.
      _navigators[index].currentState?.popUntil((r) => r.isFirst);
    }
    setState(() => _tab = index);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final nav = _navigators[_tab].currentState;
        if (nav != null && nav.canPop()) {
          nav.maybePop();
        } else if (_tab != 0) {
          setState(() => _tab = 0);
        }
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab,
          children: [
            for (var i = 0; i < _paginas.length; i++)
              Navigator(
                key: _navigators[i],
                onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _paginas[i]),
              ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _kies,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Start'),
            NavigationDestination(
              icon: Icon(Icons.menu_book_outlined),
              selectedIcon: Icon(Icons.menu_book),
              label: 'Recepten',
            ),
            NavigationDestination(
              icon: Icon(Icons.calendar_month_outlined),
              selectedIcon: Icon(Icons.calendar_month),
              label: 'Planner',
            ),
            NavigationDestination(icon: Icon(Icons.checklist), label: 'Winkelen'),
            NavigationDestination(icon: Icon(Icons.tune), label: 'Instellingen'),
          ],
        ),
      ),
    );
  }
}
