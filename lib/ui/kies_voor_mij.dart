import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/kiezer.dart';
import '../data/models.dart';
import '../theme.dart';
import 'datum.dart';
import 'recipe_widgets.dart';

/// "Kies voor mij": de gebruiker kiest een paar wensen, de app kiest een recept.
Future<void> kiesVoorMij(BuildContext context, {DateTime? dag}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useRootNavigator: true,
  useSafeArea: true,
  backgroundColor: Colors.white,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
  builder: (_) => _KiesVoorMij(beginDag: dag),
);

const _tijden = <(String, int?)>[('Maakt niet uit', null), ('Tot 20 min', 20), ('Tot 40 min', 40), ('Tot 1 uur', 60)];
const _soorten = <(String, VleesVisVega)>[
  ('Vlees', VleesVisVega.vlees),
  ('Vis', VleesVisVega.vis),
  ('Vega', VleesVisVega.vega),
];
const _afwisselingen = <(String, Afwisseling)>[
  ('Maakt niet uit', Afwisseling.maaktNietUit),
  ('Niet recent gepland', Afwisseling.nietRecent),
  ('Alleen favorieten', Afwisseling.favorieten),
];

class _KiesVoorMij extends StatefulWidget {
  const _KiesVoorMij({this.beginDag});
  final DateTime? beginDag;

  @override
  State<_KiesVoorMij> createState() => _KiesVoorMijState();
}

class _KiesVoorMijState extends State<_KiesVoorMij> {
  String? _hoofd;
  String? _sub;
  int? _maxMinuten;
  VleesVisVega? _soort;
  Afwisseling _afwisseling = Afwisseling.maaktNietUit;
  late DateTime _dag;
  Recipe? _gekozen;

  final _vandaag = alleenDag(DateTime.now());
  late final _dagen = [for (var i = 0; i < 7; i++) DateTime(_vandaag.year, _vandaag.month, _vandaag.day + i)];

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    // Standaard: de gekozen dag, anders de eerste dag waar nog niets op staat.
    _dag = widget.beginDag ?? _dagen.firstWhere((d) => state.geplandOp(d).isEmpty, orElse: () => _dagen.first);
  }

  Wensen get _wensen =>
      Wensen(categorieId: _sub ?? _hoofd, maxMinuten: _maxMinuten, soort: _soort, afwisseling: _afwisseling);

  void _wijzig(VoidCallback f) => setState(() {
    f();
    _gekozen = null;
  });

  String _kortLabel(DateTime d) {
    final (hoofd, _) = dagLabel(d, _vandaag);
    if (hoofd == 'Vandaag' || hoofd == 'Morgen') return hoofd;
    return '${dagNamen[d.weekday - 1].substring(0, 2)} ${d.day}';
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final accent = state.accent;
    final passend = passendeRecepten(state.recepten, _wensen, recentGepland: state.recentGepland());
    final metRecepten = [
      for (final c in state.hoofdcategorieen)
        if (state.aantalRecepten(c.id) > 0) c,
    ];
    final subs = _hoofd == null
        ? const <Category>[]
        : [
            for (final s in state.subcategorieenVan(_hoofd!))
              if (state.aantalRecepten(s.id) > 0) s,
          ];

    Widget keuze(String tekst, bool gekozen, VoidCallback onTap) => ChoiceChip(
      label: Text(tekst),
      selected: gekozen,
      onSelected: (_) => onTap(),
      backgroundColor: const Color(0xFFEEF1F3),
      selectedColor: Color.lerp(accent, Colors.white, 0.6),
      checkmarkColor: Colors.black,
      side: BorderSide.none,
      labelStyle: const TextStyle(color: Colors.black, fontWeight: FontWeight.w600),
    );

    Widget groep(String titel, List<Widget> chips) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titel, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: chips),
        ],
      ),
    );

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Row(
            children: [
              Icon(Icons.casino_outlined, color: accent),
              const SizedBox(width: 8),
              const Text('Kies voor mij', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Geef aan waar je zin in hebt; de app kiest een recept.',
            style: TextStyle(color: gedempt, fontSize: 13.5),
          ),
          groep('Voor welke dag?', [
            for (final d in _dagen)
              keuze(_kortLabel(d), alleenDag(d) == alleenDag(_dag), () => _wijzig(() => _dag = d)),
          ]),
          groep('Soort gerecht', [
            keuze('Maakt niet uit', _hoofd == null, () => _wijzig(() => _hoofd = _sub = null)),
            for (final c in metRecepten)
              keuze(
                c.naam,
                _hoofd == c.id,
                () => _wijzig(() {
                  _hoofd = c.id;
                  _sub = null;
                }),
              ),
          ]),
          if (subs.isNotEmpty)
            groep('Welke ${state.categorie(_hoofd)!.naam.toLowerCase()}?', [
              keuze('Maakt niet uit', _sub == null, () => _wijzig(() => _sub = null)),
              for (final s in subs) keuze(s.naam, _sub == s.id, () => _wijzig(() => _sub = s.id)),
            ]),
          groep('Bereidingstijd', [
            for (final (tekst, min) in _tijden)
              keuze(tekst, _maxMinuten == min, () => _wijzig(() => _maxMinuten = min)),
          ]),
          groep('Dierlijke eiwitten', [
            keuze('Maakt niet uit', _soort == null, () => _wijzig(() => _soort = null)),
            for (final (tekst, v) in _soorten) keuze(tekst, _soort == v, () => _wijzig(() => _soort = v)),
          ]),
          groep('Afwisseling', [
            for (final (tekst, a) in _afwisselingen)
              keuze(tekst, _afwisseling == a, () => _wijzig(() => _afwisseling = a)),
          ]),
          const SizedBox(height: 18),
          if (_gekozen != null) ...[
            Text(
              'Wat dacht je van…',
              style: TextStyle(color: accent, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            RecipeTile(recept: _gekozen!),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accent,
                      side: BorderSide(color: accent),
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: passend.length > 1
                        ? () => setState(() => _gekozen = kiesWillekeurig(passend, vorige: _gekozen!.id))
                        : null,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Ander recept'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () async {
                      final r = _gekozen!;
                      final messenger = ScaffoldMessenger.of(context);
                      final nav = Navigator.of(context);
                      await state.zetInPlanner(_dag, r.id);
                      nav.pop();
                      messenger
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(content: Text('${r.naam} staat op ${dagVolledig(_dag)}.')));
                    },
                    icon: const Icon(Icons.event_available),
                    label: Text('Op ${_kortLabel(_dag).toLowerCase()}'),
                  ),
                ),
              ],
            ),
          ] else ...[
            Text(
              switch (passend.length) {
                0 => 'Geen recepten die hierbij passen. Kies wat ruimer.',
                1 => 'Er past 1 recept.',
                final n => 'Er passen $n recepten.',
              },
              textAlign: TextAlign.center,
              style: const TextStyle(color: gedempt),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: passend.isEmpty ? null : () => setState(() => _gekozen = kiesWillekeurig(passend)),
              icon: const Icon(Icons.casino_outlined),
              label: const Text('Kies een recept'),
            ),
          ],
        ],
      ),
    );
  }
}
