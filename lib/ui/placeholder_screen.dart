import 'package:material_ui/material_ui.dart';

import '../theme.dart';

/// Tijdelijk scherm voor onderdelen die in een latere fase komen.
class PlaceholderScreen extends StatelessWidget {
  const PlaceholderScreen({super.key, required this.titel, required this.icoon, required this.fase});

  final String titel;
  final IconData icoon;
  final String fase;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Scaffold(
      appBar: AppBar(
        title: Text(titel, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 36,
              backgroundColor: zacht(accent),
              child: Icon(icoon, size: 32, color: accent),
            ),
            const SizedBox(height: 16),
            Text(titel, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('Komt in $fase', style: const TextStyle(color: gedempt)),
          ],
        ),
      ),
    );
  }
}
