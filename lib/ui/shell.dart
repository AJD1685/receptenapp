import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/delen.dart';
import '../data/sync.dart';
import '../versie.dart';
import 'account_scherm.dart';
import 'favorites_screen.dart';
import 'feedback.dart';
import 'gedeeld_recept_scherm.dart';
import 'home_screen.dart';
import 'importeer_scherm.dart';
import 'placeholder_screen.dart';
import 'planner_screen.dart';
import 'settings_screen.dart';
import 'wachtwoord_vergeten_scherm.dart';
import 'scherm.dart';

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
  final _volgers = List.generate(5, (_) => SchermVolger());

  /// "Start › Recept: Pasta puttanesca": waar de gebruiker nu is, voor de feedback.
  String get _waar => [_namen[_tab], ?_volgers[_tab].bovenste].join(' › ');

  static const _paginas = <Widget>[
    HomeScreen(),
    FavoritesScreen(),
    PlannerScreen(),
    PlaceholderScreen(titel: 'Boodschappen', icoon: Icons.checklist, fase: 'fase 5'),
    SettingsScreen(),
  ];

  static const _namen = ['Start', 'Favorieten', 'Planner', 'Winkelen', 'Instellingen'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maandelijkseBackup());
    WidgetsBinding.instance.addPostFrameCallback((_) => _openUitnodiging());
    WidgetsBinding.instance.addPostFrameCallback((_) => _openGedeeldRecept());
    WidgetsBinding.instance.addPostFrameCallback((_) => _openHerstel());
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _importKanaal.setMethodCallHandler((call) async {
        if (call.method == 'gedeeld') await _haalGedeeld();
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _haalGedeeld());
    }
    // Terug in de app: meteen kijken of er iets veranderd is op een ander apparaat.
    _levenscyclus = AppLifecycleListener(onResume: () => context.read<AppState>().sync.synchroniseer());
  }

  late final AppLifecycleListener _levenscyclus;

  @override
  void dispose() {
    _levenscyclus.dispose();
    super.dispose();
  }

  static const _importKanaal = MethodChannel('recepten/import');

  /// Android: een recept dat vanuit een andere app met "Delen" naar Recepten is gestuurd.
  Future<void> _haalGedeeld() async {
    final Map<String, String?>? gedeeld;
    try {
      gedeeld = (await _importKanaal.invokeMapMethod<String, String?>('haalGedeeld'));
    } catch (_) {
      return;
    }
    if (gedeeld == null || !mounted) return;
    _kies(0);
    _navigators[0].currentState?.popUntil((r) => r.isFirst);
    final doel = _navigators[0].currentContext;
    if (doel != null && doel.mounted) await importeerGedeeld(doel, gedeeld);
  }

  /// Webapp geopend via een uitnodigingslink: meteen het scherm om een account te maken.
  void _openUitnodiging() {
    final uitnodiging = Uitnodiging.uitLink(Uri.base.toString(), standaardServer: standaardServer);
    if (uitnodiging == null || context.read<AppState>().sync.verbonden) return;
    _kies(4);
    Navigator.of(context).push(scherm('Synchroniseren', AccountScherm(uitnodiging: uitnodiging)));
  }

  /// Webapp geopend via de link in een herstelmail: een nieuw wachtwoord kiezen.
  void _openHerstel() {
    final link = HerstelLink.uitLink(Uri.base.toString(), standaardServer: standaardServer);
    if (link == null) return;
    _kies(4);
    Navigator.of(context).push(scherm('Nieuw wachtwoord', NieuwWachtwoordScherm(link: link)));
  }

  /// Webapp geopend via een deellink: het gedeelde recept tonen.
  void _openGedeeldRecept() {
    final link = DeelLink.uitLink(Uri.base.toString(), standaardServer: standaardServer);
    if (link == null) return;
    _navigators[0].currentState?.push(scherm('Gedeeld recept', GedeeldReceptScherm(link: link)));
  }

  /// Android: één keer per maand stil een back-up in de gekozen map.
  Future<void> _maandelijkseBackup() async {
    try {
      final gemaakt = await context.read<AppState>().automatischeBackup();
      if (gemaakt && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Maandelijkse back-up gemaakt.')));
      }
    } catch (_) {
      // Lukt het niet (map weg, geen toegang), dan zie je dat in Instellingen.
    }
  }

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
        body: Stack(
          children: [
            IndexedStack(
              index: _tab,
              children: [
                for (var i = 0; i < _paginas.length; i++)
                  Navigator(
                    key: _navigators[i],
                    observers: [_volgers[i]],
                    onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => _paginas[i]),
                  ),
              ],
            ),
            // Feedback-lipje in de rechterkantlijn; weg zolang het toetsenbord open is.
            if (MediaQuery.viewInsetsOf(context).bottom == 0)
              Positioned(
                right: 0,
                top: MediaQuery.sizeOf(context).height * 0.42,
                child: FeedbackLipje(pagina: () => _waar),
              ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _kies,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Start'),
            NavigationDestination(icon: Icon(Icons.star_border), selectedIcon: Icon(Icons.star), label: 'Favorieten'),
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
