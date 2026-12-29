import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:receptenapp/app_state.dart';
import 'package:receptenapp/main.dart';
import 'package:receptenapp/theme.dart';
import 'package:receptenapp/ui/recipe_edit_screen.dart';
import 'package:sembast/sembast_memory.dart';

Future<AppState> _start(WidgetTester tester) async {
  final state = await tester.runAsync(() async {
    final s = AppState(await newDatabaseFactoryMemory().openDatabase('w.db'));
    await s.laad();
    await s.voegVoorbeeldenToe();
    return s;
  });
  await tester.pumpWidget(ChangeNotifierProvider.value(value: state!, child: const ReceptenApp()));
  await tester.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('beginscherm toont titel, zoekveld en categorieën', (tester) async {
    await _start(tester);
    expect(find.text('Recepten'), findsOneWidget);
    expect(find.text('Hapjes'), findsOneWidget);
    expect(find.bySemanticsLabel('Feedback of idee sturen'), findsOneWidget);
    expect(find.text('Categorieën'), findsOneWidget);
    expect(find.text('Hoofdgerecht'), findsOneWidget);
    expect(find.text('Slowcooker'), findsOneWidget);
    expect(find.text('Alle recepten'), findsOneWidget);
    for (final tab in ['Start', 'Favorieten', 'Planner', 'Winkelen', 'Instellingen']) {
      expect(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)), findsOneWidget);
    }
  });

  testWidgets('zoeken op ingrediënt toont het recept', (tester) async {
    await _start(tester);
    await tester.enterText(find.byType(TextField), 'kappertjes');
    await tester.pumpAndSettle();
    expect(find.text('Pasta puttanesca'), findsOneWidget);
    expect(find.textContaining('1 resultaat'), findsOneWidget);
  });

  testWidgets('Hoofdgerecht toont subcategorieën als chips', (tester) async {
    await _start(tester);
    await tester.tap(find.text('Hoofdgerecht'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'Pasta'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'Stoof'), findsOneWidget);
    expect(find.text('Pasta puttanesca'), findsOneWidget);
  });

  testWidgets('accentkleur wisselen in Instellingen kleurt de app', (tester) async {
    final state = await _start(tester);
    await tester.tap(find.text('Instellingen'));
    await tester.pumpAndSettle();
    // De accentkleur staat onderaan.
    await tester.scrollUntilVisible(find.text('Accentkleur'), 300, scrollable: find.byType(Scrollable).last);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Framboos'));
    await tester.pumpAndSettle();
    expect(state.accentIndex, 5);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme!.colorScheme.primary, accentKleuren[5].kleur);
  });

  testWidgets('Start brengt je terug naar het beginscherm', (tester) async {
    await _start(tester);
    await tester.tap(find.text('Hoofdgerecht'));
    await tester.pumpAndSettle();
    expect(find.text('Categorieën'), findsNothing);
    await tester.tap(find.text('Instellingen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('Categorieën'), findsOneWidget);
  });

  Future<void> openPuttanesca(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _start(tester);
    await tester.enterText(find.byType(TextField), 'puttanesca');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pasta puttanesca'));
    await tester.pumpAndSettle();
  }

  testWidgets('receptscherm: personen + rekent ingrediënten om', (tester) async {
    await openPuttanesca(tester);
    expect(find.text('voor 4 personen'), findsOneWidget);
    expect(find.text('400 g'), findsOneWidget);
    expect(find.text('Lekker erbij'), findsOneWidget);
    expect(find.text('Voedingswaarde per portie'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Eén persoon meer'));
    await tester.pumpAndSettle();
    expect(find.text('voor 5 personen'), findsOneWidget);
    expect(find.text('500 g'), findsOneWidget);
    expect(find.text('2½ teentjes'), findsOneWidget);
    // Voedingswaarde uitklappen
    await tester.tap(find.text('Voedingswaarde per portie'));
    await tester.pumpAndSettle();
    expect(find.text('459 kcal'), findsOneWidget);
  });

  testWidgets('recept bewerken: naam wijzigen en opslaan', (tester) async {
    await openPuttanesca(tester);
    await tester.tap(find.byTooltip('Bewerken'));
    await tester.pumpAndSettle();
    expect(find.text('Bewerken'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Pasta puttanesca'), 'Pasta puttanesca extra');
    await tester.tap(find.text('Opslaan'));
    await tester.pumpAndSettle();
    expect(find.text('Pasta puttanesca extra'), findsOneWidget);
    expect(find.text('Bewerken'), findsNothing);
  });

  testWidgets('importeren vanuit een categorie komt in die categorie', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = await _start(tester);
    await tester.tap(find.text('Slowcooker'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Recept toevoegen').last);
    await tester.pumpAndSettle();
    for (final keuze in ['Nieuw recept', 'Van een website of social media', 'Foto van een recept', 'PDF']) {
      expect(find.text(keuze), findsOneWidget);
    }
    await tester.tap(find.text('Tekst plakken'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).last,
      'Pannenkoeken met stroop\n\nIngrediënten:\n250 g bloem\n500 ml melk\n\nBereiding:\n1. Klop het beslag.\n2. Bak de pannenkoeken.',
    );
    await tester.pump();
    await tester.tap(find.text('Herkennen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Opslaan'));
    await tester.pumpAndSettle();
    final r = state.recepten.firstWhere((r) => r.naam == 'Pannenkoeken met stroop');
    expect(state.categorie(r.categorieId)?.naam, 'Slowcooker');
  });

  testWidgets('nieuw recept via het plusje', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = await _start(tester);
    await tester.tap(find.byTooltip('Recept toevoegen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nieuw recept'));
    await tester.pumpAndSettle();
    // Opslaan zonder naam mag niet
    await tester.tap(find.text('Opslaan'));
    await tester.pumpAndSettle();
    expect(find.text('Vul een naam in'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Bijv. Pasta puttanesca'), 'Tosti');
    await tester.enterText(find.byKey(const ValueKey('hoeveelheid')).first, '2 plakjes');
    await tester.enterText(find.widgetWithText(TextField, 'Ingrediënt').first, 'kaas');
    await tester.enterText(find.widgetWithText(TextField, 'Stap 1'), 'Bak de tosti goudbruin.');
    await tester.tap(find.text('Opslaan'));
    await tester.pumpAndSettle();
    final tosti = state.recepten.firstWhere((r) => r.naam == 'Tosti');
    expect(tosti.ingredienten.single.hoeveelheid, 2);
    expect(tosti.ingredienten.single.eenheid, 'plakjes');
    expect(tosti.stappen, ['Bak de tosti goudbruin.']);
    // Na opslaan zie je het nieuwe recept
    expect(find.text('Bak de tosti goudbruin.'), findsOneWidget);
    expect(find.text('2 plakjes'), findsOneWidget);
  });

  testWidgets('recept verwijderen vanuit bewerken', (tester) async {
    await openPuttanesca(tester);
    await tester.tap(find.byTooltip('Bewerken'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Recept verwijderen'),
      400,
      scrollable: find.descendant(of: find.byType(RecipeEditScreen), matching: find.byType(Scrollable)).first,
    );
    await tester.tap(find.text('Recept verwijderen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Verwijderen'));
    await tester.pumpAndSettle();
    expect(find.text('Categorieën'), findsNothing, reason: 'zoekresultaten blijven staan');
    expect(find.text('Pasta puttanesca'), findsNothing);
  });

  testWidgets('categorie toevoegen via Instellingen verschijnt op het beginscherm', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _start(tester);
    await tester.tap(find.text('Instellingen'));
    await tester.pumpAndSettle();
    expect(find.text('Je hebt nog geen back-up gemaakt.'), findsOneWidget);
    await tester.tap(find.text('Categorieën beheren'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Categorie'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Slowcooker');
    await tester.tap(find.text('Bewaren'));
    await tester.pumpAndSettle();
    expect(find.text('Deze naam bestaat al'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Bakken');
    await tester.tap(find.text('Bewaren'));
    await tester.pumpAndSettle();
    expect(find.text('Bakken'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('Bakken'), findsOneWidget);
  });

  testWidgets('ster zetten: recept staat in Favorieten', (tester) async {
    await openPuttanesca(tester);
    await tester.tap(find.byTooltip('Favoriet'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Favorieten'));
    await tester.pumpAndSettle();
    expect(find.text('Pasta puttanesca'), findsOneWidget);
    expect(find.text('Nog geen favorieten'), findsNothing);
  });

  testWidgets('recept in de planner zetten via dagkeuze', (tester) async {
    await openPuttanesca(tester);
    await tester.tap(find.byTooltip('In weekplanner zetten'));
    await tester.pumpAndSettle();
    expect(find.text('Op welke dag?'), findsOneWidget);
    await tester.tap(find.textContaining('Morgen', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.textContaining('Pasta puttanesca staat op'), findsOneWidget);
    await tester.tap(find.text('Planner'));
    await tester.pumpAndSettle();
    expect(find.text('Pasta puttanesca'), findsOneWidget);
    await tester.tap(find.byTooltip('Pasta puttanesca weghalen'));
    await tester.pumpAndSettle();
    expect(find.text('Pasta puttanesca'), findsNothing);
  });

  testWidgets('feedbackformulier opent en vraagt om een bericht', (tester) async {
    await _start(tester);
    await tester.tap(find.bySemanticsLabel('Feedback of idee sturen'));
    await tester.pumpAndSettle();
    expect(find.text('Idee of opmerking?'), findsOneWidget);
    await tester.tap(find.text('Versturen'));
    await tester.pumpAndSettle();
    expect(find.text('Schrijf eerst je idee of opmerking'), findsOneWidget);
  });

  testWidgets('Kies voor mij zet een passend recept in de planner', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = await _start(tester);
    await tester.tap(find.text('Planner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kies voor mij'));
    await tester.pumpAndSettle();
    // 'Maakt niet uit' zoekt alleen in de hoofdgerechten (dus niet de slowcooker of het ontbijt).
    expect(find.text('Er past 1 recept.'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Tot 20 min'));
    await tester.pumpAndSettle();
    expect(find.text('Er past 1 recept.'), findsOneWidget);
    await tester.tap(find.text('Kies een recept'));
    await tester.pumpAndSettle();
    expect(find.text('Wat dacht je van…'), findsOneWidget);
    await tester.tap(find.textContaining('Op '));
    await tester.pumpAndSettle();
    expect(state.planning.values.expand((x) => x), [state.recepten.firstWhere((r) => r.naam == 'Pasta puttanesca').id]);
  });
}
