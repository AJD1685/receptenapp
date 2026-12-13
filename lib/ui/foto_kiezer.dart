import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/fotozoeker.dart';
import '../theme.dart';

/// Laat foto's van Pixabay zien bij een zoekterm; geeft de gekozen foto terug.
Future<(Uint8List, FotoBron)?> kiesOnlineFoto(BuildContext context, {required String zoekterm}) =>
    showModalBottomSheet<(Uint8List, FotoBron)>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _FotoKiezer(begin: zoekterm),
    );

class _FotoKiezer extends StatefulWidget {
  const _FotoKiezer({required this.begin});
  final String begin;

  @override
  State<_FotoKiezer> createState() => _FotoKiezerState();
}

class _FotoKiezerState extends State<_FotoKiezer> {
  late final _veld = TextEditingController(text: widget.begin);
  List<FotoTreffer>? _treffers;
  String? _fout;
  int? _bezigMet;

  @override
  void initState() {
    super.initState();
    _zoek();
  }

  @override
  void dispose() {
    _veld.dispose();
    super.dispose();
  }

  Future<void> _zoek() async {
    final term = _veld.text.trim();
    if (term.isEmpty) return;
    setState(() {
      _treffers = null;
      _fout = null;
    });
    try {
      final t = await context.read<AppState>().fotoZoeker.zoek(term);
      if (mounted) setState(() => _treffers = t);
    } catch (_) {
      if (mounted) setState(() => _fout = 'Zoeken lukte niet. Heb je internet?');
    }
  }

  Future<void> _kies(FotoTreffer t) async {
    setState(() => _bezigMet = t.id);
    try {
      final bytes = await context.read<AppState>().fotoZoeker.download(t);
      if (mounted) Navigator.pop(context, (bytes, FotoBron(fotograaf: t.fotograaf, pagina: t.pagina)));
    } catch (_) {
      if (mounted) {
        setState(() {
          _bezigMet = null;
          _fout = 'Deze foto kon niet worden opgehaald. Kies een andere.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.watch<AppState>().accent;
    final treffers = _treffers;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Foto zoeken', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                TextField(
                  controller: _veld,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => _zoek(),
                  decoration: InputDecoration(
                    hintText: 'Bijvoorbeeld: fajita ovenschotel',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(tooltip: 'Zoeken', icon: const Icon(Icons.arrow_forward), onPressed: _zoek),
                  ),
                ),
                if (_fout != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(_fout!, style: const TextStyle(color: Color(0xFFB42318))),
                  ),
              ],
            ),
          ),
          Expanded(
            child: treffers == null
                ? Center(child: _fout == null ? CircularProgressIndicator(color: accent) : const SizedBox())
                : treffers.isEmpty
                ? const Center(
                    child: Text('Niets gevonden. Probeer andere woorden.', style: TextStyle(color: gedempt)),
                  )
                : GridView.builder(
                    controller: scroll,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 220,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      childAspectRatio: 1.1,
                    ),
                    itemCount: treffers.length,
                    itemBuilder: (context, i) {
                      final t = treffers[i];
                      return Semantics(
                        button: true,
                        label: 'Foto van ${t.fotograaf} kiezen',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _bezigMet == null ? () => _kies(t) : null,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      Image.network(
                                        t.klein,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, _, _) => ColoredBox(color: zacht(accent)),
                                      ),
                                      if (_bezigMet == t.id)
                                        const ColoredBox(
                                          color: Color(0x88FFFFFF),
                                          child: Center(child: CircularProgressIndicator()),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  t.fotograaf,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5, color: gedempt),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Text('Gratis foto’s van Pixabay', style: TextStyle(fontSize: 12, color: gedempt)),
          ),
        ],
      ),
    );
  }
}
