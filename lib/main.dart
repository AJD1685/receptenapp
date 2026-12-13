import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
import 'data/db_open.dart';
import 'theme.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = await openAppDatabase();
  final state = AppState(db);
  await state.laad();
  await state.sync.start();
  runApp(ChangeNotifierProvider.value(value: state, child: const ReceptenApp()));
}

class ReceptenApp extends StatelessWidget {
  const ReceptenApp({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = context.select<AppState, Color>((s) => s.accent);
    return MaterialApp(
      title: 'Recepten',
      debugShowCheckedModeBanner: false,
      theme: bouwThema(accent),
      home: const AppShell(),
    );
  }
}
