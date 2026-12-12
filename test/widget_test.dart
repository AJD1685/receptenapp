import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:receptenapp/app_state.dart';
import 'package:receptenapp/main.dart';
import 'package:receptenapp/theme.dart';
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
    expect(find.text('Recepten'), findsNWidgets(2), reason: 'titel en tabblad');
    expect(find.text('Categorieën'), findsOneWidget);
    expect(find.text('Hoofdgerecht'), findsOneWidget);
    expect(find.text('Slowcooker'), findsOneWidget);
    expect(find.text('Alle'), findsOneWidget);
    for (final tab in ['Start', 'Recepten', 'Planner', 'Winkelen', 'Instellingen']) {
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
}
