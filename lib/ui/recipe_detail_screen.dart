import 'dart:ui' as ui show ImageFilter;
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../app_state.dart';
import '../data/delen.dart';
import '../data/hoeveelheid.dart';
import '../data/models.dart';
import '../data/sync.dart' show foutTekst;
import '../theme.dart';
import '../versie.dart';
import 'categorie_icoon.dart';
import 'planner_screen.dart';
import 'recipe_edit_screen.dart';
import 'scherm.dart';

/// Labels en eenheden van de voedingswaarden, in vaste volgorde.
const voedingLabels = <String, (String, String)>{
  'energie': ('Energie', 'kcal'),
  'vet': ('Vet', 'g'),
  'verzadigd': ('  waarvan verzadigd', 'g'),
  'koolhydraten': ('Koolhydraten', 'g'),
  'suikers': ('  waarvan suikers', 'g'),
  'vezels': ('Vezels', 'g'),
  'eiwit': ('Eiwit', 'g'),
  'zout': ('Zout', 'g'),
};

const _maanden = [
  'januari',
  'februari',
  'maart',
  'april',
  'mei',
  'juni',
  'juli',
  'augustus',
  'september',
  'oktober',
  'november',
  'december',
];

String datumTekst(DateTime d) => '${d.day} ${_maanden[d.month - 1]} ${d.year}';

/// Het gerechtscherm: foto, personen +/–, ingrediënten, bereiding,
/// "Lekker erbij", voedingswaarde en bron.
class RecipeDetailScreen extends StatefulWidget {
  const RecipeDetailScreen({super.key, required this.receptId});
  final String receptId;

  @override
  State<RecipeDetailScreen> createState() => _RecipeDetailScreenState();
}

class _RecipeDetailScreenState extends State<RecipeDetailScreen> {
  final _scroll = ScrollController();
  final _ingredientenKey = GlobalKey();
  final _bereidingKey = GlobalKey();
  final _erbij = TextEditingController();
  late final AppState _state;
  Timer? _erbijTimer;
  int? _personen;
  bool _voedingOpen = false;
  bool _bijBereiding = false;
  String? _geladenErbij;

  @override
  void initState() {
    super.initState();
    _state = context.read<AppState>();
    _scroll.addListener(_volgScroll);
    _scroll.addListener(_volgKop);
    // Scherm aan laten tijdens het koken.
    WakelockPlus.enable().catchError((_) {});
  }

  @override
  void dispose() {
    _bewaarErbij(later: true);
    WakelockPlus.disable().catchError((_) {});
    _scroll.dispose();
    _erbij.dispose();
    super.dispose();
  }

  bool _kopWeg = false;

  /// Is de foto voorbij? Dan een witte balk achter de statusbalk, zodat de tekst
  /// niet onder de klok en meldingen door schuift.
  void _volgKop() {
    final weg = _scroll.offset > 270 - MediaQuery.paddingOf(context).top - 24;
    if (weg != _kopWeg) setState(() => _kopWeg = weg);
  }

  void _volgScroll() {
    final box = _bereidingKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return;
    final y = box.localToGlobal(Offset.zero).dy;
    final bij = y < MediaQuery.sizeOf(context).height * 0.55;
    if (bij != _bijBereiding) setState(() => _bijBereiding = bij);
  }

  /// Scrolt zo dat het kopje net onder de statusbalk (klok, meldingen) staat.
  void _ga(GlobalKey key) {
    final box = key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !_scroll.hasClients) return;
    final boven = MediaQuery.paddingOf(context).top + 12;
    final doel = (_scroll.offset + box.localToGlobal(Offset.zero).dy - boven).clamp(
      0.0,
      _scroll.position.maxScrollExtent,
    );
    _scroll.animateTo(doel, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  void _erbijGewijzigd(String _) {
    _erbijTimer?.cancel();
    _erbijTimer = Timer(const Duration(milliseconds: 700), _bewaarErbij);
  }

  void _bewaarErbij({bool later = false}) {
    _erbijTimer?.cancel();
    final recept = _state.recepten.where((r) => r.id == widget.receptId).firstOrNull;
    final tekst = _erbij.text.trim();
    if (recept != null && _geladenErbij != null && tekst != recept.lekkerErbij) {
      _geladenErbij = tekst;
      final nieuw = recept.copyWith(lekkerErbij: tekst);
      // Tijdens het sluiten van het scherm niet direct de boom laten herbouwen.
      later ? scheduleMicrotask(() => _state.bewaar(nieuw)) : _state.bewaar(nieuw);
    }
  }

  Future<void> _bewerk(Recipe recept) async {
    _bewaarErbij();
    await Navigator.of(context).push(
      scherm(
        'Recept bewerken: ${recept.naam}',
        RecipeEditScreen(recept: _state.recepten.firstWhere((r) => r.id == recept.id)),
      ),
    );
    // Was het recept verwijderd? Dan terug naar de lijst.
    if (!mounted) return;
    if (!_state.recepten.any((r) => r.id == widget.receptId)) Navigator.of(context).pop();
  }

  /// Ingelogd: een link naar het recept in de webapp. Anders (of als dat niet lukt) als tekst.
  Future<void> _deel(Recipe recept, int personen) async {
    final sync = _state.sync;
    if (!sync.verbonden) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Je bent niet ingelogd bij Synchroniseren, dus het recept is als tekst gedeeld. Log in voor een link.',
          ),
        ),
      );
      return _deelAlsTekst(recept, personen);
    }
    String? naam(String? id) => _state.categorieen.where((c) => c.id == id).firstOrNull?.naam;
    final melding = ScaffoldMessenger.of(context);
    final String link;
    try {
      final id = await sync.deelRecept(
        recept.id,
        deelGegevens(recept, categorieNaam: naam(recept.categorieId), subcategorieNaam: naam(recept.subcategorieId)),
        _state.foto(recept.id),
      );
      link = DeelLink(server: sync.server!, id: id).alsLink(webAppAdres, standaardServer: standaardServer);
    } catch (e) {
      melding.showSnackBar(
        SnackBar(content: Text('Een link maken lukte niet: ${foutTekst(e)} Het recept wordt als tekst gedeeld.')),
      );
      return _deelAlsTekst(recept, personen);
    }
    try {
      final r = await SharePlus.instance.share(ShareParams(text: '${recept.naam}\n$link', subject: recept.naam));
      if (r.status != ShareResultStatus.unavailable) return;
    } catch (_) {
      // Geen deelmenu (bijvoorbeeld een browser op de computer): dan kopiëren.
    }
    await Clipboard.setData(ClipboardData(text: link));
    melding.showSnackBar(const SnackBar(content: Text('Link naar het recept gekopieerd.')));
  }

  void _deelAlsTekst(Recipe recept, int personen) {
    final factor = personen / recept.personen;
    final b = StringBuffer()
      ..writeln(recept.naam)
      ..writeln('$personen personen · ${tijdTekst(recept.totaleTijd)}')
      ..writeln()
      ..writeln('Ingrediënten');
    for (final i in recept.ingredienten) {
      final h = hoeveelheidTekst(i, factor);
      b.writeln('- ${h.isEmpty ? '' : '$h '}${i.naam}');
    }
    b
      ..writeln()
      ..writeln('Bereiding');
    for (var s = 0; s < recept.stappen.length; s++) {
      b.writeln('${s + 1}. ${recept.stappen[s]}');
    }
    if (recept.lekkerErbij.isNotEmpty) {
      b
        ..writeln()
        ..writeln('Lekker erbij: ${recept.lekkerErbij}');
    }
    if (recept.bron.isNotEmpty) {
      b
        ..writeln()
        ..writeln('Bron: ${recept.bron}');
    }
    SharePlus.instance.share(ShareParams(text: b.toString().trim(), subject: recept.naam));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final recept = state.recepten.where((r) => r.id == widget.receptId).firstOrNull;
    if (recept == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Recept niet gevonden.')),
      );
    }
    if (_geladenErbij != recept.lekkerErbij) {
      // Eerste keer, of het recept is elders gewijzigd.
      _geladenErbij = recept.lekkerErbij;
      _erbij.text = recept.lekkerErbij;
    }
    final accent = state.accent;
    final personen = _personen ?? recept.personen;
    final factor = personen / recept.personen;
    final foto = state.foto(recept.id);
    final cat = state.categorie(recept.categorieId);
    final sub = state.categorie(recept.subcategorieId);
    final onderdelen = [
      if (recept.tijdSnijden > 0) '${recept.tijdSnijden} snijden',
      if (recept.tijdKoken > 0) '${tijdTekst(recept.tijdKoken)} koken',
      if (recept.tijdBakken > 0) '${tijdTekst(recept.tijdBakken)} bakken',
    ].join(' · ');

    return Scaffold(
      body: Stack(
        children: [
          ListView(
            controller: _scroll,
            padding: EdgeInsets.zero,
            children: [
              // Foto met knoppen
              SizedBox(
                height: 270,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (foto != null)
                      Image.memory(foto, fit: BoxFit.cover, gaplessPlayback: true)
                    else
                      ColoredBox(
                        color: tegelKleur(accent),
                        child: Center(
                          child: CategorieIcoon(categorieId: recept.categorieId, accent: accent, grootte: 130),
                        ),
                      ),
                    if (foto != null && state.fotoBronnen[recept.id] != null)
                      Positioned(
                        right: 12,
                        bottom: 32,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0x66000000),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Foto: ${state.fotoBronnen[recept.id]!.fotograaf} via Pixabay',
                            style: const TextStyle(color: Colors.white, fontSize: 11),
                          ),
                        ),
                      ),
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      height: 24,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                        ),
                      ),
                    ),
                    SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _RondeKnop(
                              icoon: Icons.arrow_back,
                              tip: 'Terug',
                              onTap: () => Navigator.of(context).maybePop(),
                            ),
                            const Spacer(),
                            _RondeKnop(
                              icoon: recept.favoriet ? Icons.star : Icons.star_border,
                              kleur: recept.favoriet ? accent : null,
                              tip: recept.favoriet ? 'Geen favoriet meer' : 'Favoriet',
                              onTap: () => state.bewaar(recept.copyWith(favoriet: !recept.favoriet)),
                            ),
                            const SizedBox(width: 8),
                            _RondeKnop(
                              icoon: Icons.calendar_month_outlined,
                              tip: 'In weekplanner zetten',
                              onTap: () => zetReceptInPlanner(context, recept),
                            ),
                            const SizedBox(width: 8),
                            _RondeKnop(icoon: Icons.share_outlined, tip: 'Delen', onTap: () => _deel(recept, personen)),
                            const SizedBox(width: 8),
                            _RondeKnop(icoon: Icons.edit_outlined, tip: 'Bewerken', onTap: () => _bewerk(recept)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 130),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      recept.naam,
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, letterSpacing: -0.5),
                    ),
                    if (cat != null) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _Label(tekst: cat.naam, accent: accent),
                          if (sub != null) _Label(tekst: sub.naam, accent: accent),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _Kaart(
                              titel: 'Personen',
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  _PlusMin(
                                    icoon: Icons.remove,
                                    tip: 'Eén persoon minder',
                                    accent: accent,
                                    gevuld: false,
                                    onTap: personen > 1 ? () => setState(() => _personen = personen - 1) : null,
                                  ),
                                  Text('$personen', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                                  _PlusMin(
                                    icoon: Icons.add,
                                    tip: 'Eén persoon meer',
                                    accent: accent,
                                    gevuld: true,
                                    onTap: personen < 99 ? () => setState(() => _personen = personen + 1) : null,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _Kaart(
                              titel: 'Bereidingstijd',
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tijdTekst(recept.totaleTijd),
                                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                                  ),
                                  if (onderdelen.isNotEmpty)
                                    Text(onderdelen, style: const TextStyle(fontSize: 11.5, color: gedempt)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Row(
                      key: _ingredientenKey,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        const Expanded(
                          child: Text('Ingrediënten', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                        ),
                        Text(
                          'voor $personen ${personen == 1 ? 'persoon' : 'personen'}',
                          style: const TextStyle(fontSize: 13, color: gedempt),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    if (recept.ingredienten.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Text('Nog geen ingrediënten.', style: TextStyle(color: gedempt)),
                      ),
                    for (final i in recept.ingredienten)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        decoration: const BoxDecoration(
                          border: Border(bottom: BorderSide(color: Color(0xFFEEF0F2))),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 96,
                              child: Text(
                                hoeveelheidTekst(i, factor),
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: accent),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(child: Text(i.naam, style: const TextStyle(fontSize: 15))),
                          ],
                        ),
                      ),
                    const SizedBox(height: 26),
                    Text(
                      'Bereiding',
                      key: _bereidingKey,
                      style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    if (recept.stappen.isEmpty)
                      const Text('Nog geen bereidingsstappen.', style: TextStyle(color: gedempt)),
                    for (var s = 0; s < recept.stappen.length; s++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 28,
                              height: 28,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: zacht(accent), shape: BoxShape.circle),
                              child: Text(
                                '${s + 1}',
                                style: TextStyle(color: accent, fontSize: 14, fontWeight: FontWeight.w700),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(recept.stappen[s], style: const TextStyle(fontSize: 15, height: 1.55)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                    // Lekker erbij
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                      decoration: BoxDecoration(color: zacht(accent), borderRadius: BorderRadius.circular(16)),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.restaurant, size: 16, color: accent),
                              const SizedBox(width: 6),
                              Text(
                                'Lekker erbij',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: accent),
                              ),
                            ],
                          ),
                          TextField(
                            controller: _erbij,
                            onChanged: _erbijGewijzigd,
                            onTapOutside: (_) => FocusScope.of(context).unfocus(),
                            minLines: 1,
                            maxLines: 5,
                            textCapitalization: TextCapitalization.sentences,
                            style: const TextStyle(fontSize: 14, height: 1.5),
                            decoration: const InputDecoration(
                              hintText: 'Wat eet je erbij? Bijv. een frisse salade of stokbrood',
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(vertical: 8),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Voedingswaarde
                    Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: lijn),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          InkWell(
                            onTap: () => setState(() => _voedingOpen = !_voedingOpen),
                            child: SizedBox(
                              height: 52,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                child: Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'Voedingswaarde per portie',
                                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                      ),
                                    ),
                                    Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(color: zacht(accent), shape: BoxShape.circle),
                                      child: Icon(
                                        _voedingOpen ? Icons.remove : Icons.add,
                                        size: 18,
                                        color: accent,
                                        semanticLabel: _voedingOpen ? 'Inklappen' : 'Uitklappen',
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (_voedingOpen)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                              child: recept.voeding.isEmpty
                                  ? const Padding(
                                      padding: EdgeInsets.symmetric(vertical: 8),
                                      child: Text(
                                        'Nog geen voedingswaarde bekend. Automatisch berekenen komt in fase 6.',
                                        style: TextStyle(color: gedempt, fontSize: 14),
                                      ),
                                    )
                                  : Column(
                                      children: [
                                        for (final e in voedingLabels.entries)
                                          if (recept.voeding[e.key] != null)
                                            _VoedingRegel(
                                              label: e.value.$1,
                                              waarde: recept.voeding[e.key]!,
                                              eenheid: e.value.$2,
                                            ),
                                      ],
                                    ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const Divider(height: 1, color: Color(0xFFEEF0F2)),
                    const SizedBox(height: 14),
                    if (recept.bron.isNotEmpty)
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: 'Bron: ',
                              style: TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF3D4750)),
                            ),
                            TextSpan(text: recept.bron),
                          ],
                        ),
                        style: const TextStyle(fontSize: 13, color: gedempt, height: 1.6),
                      ),
                    Text(
                      'Toegevoegd op ${datumTekst(recept.aangemaakt)}',
                      style: const TextStyle(fontSize: 13, color: gedempt, height: 1.6),
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Witte balk achter de statusbalk zodra de foto uit beeld is
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: MediaQuery.paddingOf(context).top,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _kopWeg ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: const ColoredBox(color: Colors.white),
              ),
            ),
          ),
          // Zwevende knoppen naar Ingrediënten en Bereiding
          Positioned(
            left: 0,
            right: 0,
            bottom: 18,
            child: Center(
              // Doorzichtig (met een lichte waas), maar met een stevige rand en tekst.
              child: ClipRRect(
                borderRadius: BorderRadius.circular(26),
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 2.5, sigmaY: 2.5),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(color: inkt, width: 1.6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: _PilKnop(
                            tekst: 'Ingrediënten',
                            icoon: Icons.format_list_bulleted,
                            actief: !_bijBereiding,
                            accent: accent,
                            onTap: () => _ga(_ingredientenKey),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: _PilKnop(
                            tekst: 'Bereiding',
                            icoon: Icons.soup_kitchen_outlined,
                            actief: _bijBereiding,
                            accent: accent,
                            onTap: () => _ga(_bereidingKey),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VoedingRegel extends StatelessWidget {
  const _VoedingRegel({required this.label, required this.waarde, required this.eenheid});
  final String label;
  final double waarde;
  final String eenheid;

  @override
  Widget build(BuildContext context) {
    final getal = waarde == waarde.roundToDouble() ? '${waarde.toInt()}' : '$waarde'.replaceAll('.', ',');
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: Color(0xFFEEF0F2))),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: gedempt, fontSize: 14)),
          ),
          Text('$getal $eenheid', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        ],
      ),
    );
  }
}

class _RondeKnop extends StatelessWidget {
  const _RondeKnop({required this.icoon, required this.tip, required this.onTap, this.kleur});
  final IconData icoon;
  final String tip;
  final VoidCallback onTap;
  final Color? kleur;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tip,
    child: Material(
      color: const Color(0xF0FFFFFF),
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: const Color(0x55000000),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icoon, size: 21, color: kleur ?? inkt, semanticLabel: tip),
        ),
      ),
    ),
  );
}

class _Label extends StatelessWidget {
  const _Label({required this.tekst, required this.accent});
  final String tekst;
  final Color accent;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
    decoration: BoxDecoration(color: zacht(accent), borderRadius: BorderRadius.circular(14)),
    child: Text(
      tekst,
      style: TextStyle(color: accent, fontSize: 13, fontWeight: FontWeight.w600),
    ),
  );
}

class _Kaart extends StatelessWidget {
  const _Kaart({required this.titel, required this.child});
  final String titel;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
    decoration: BoxDecoration(
      border: Border.all(color: lijn),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          titel,
          style: const TextStyle(fontSize: 11.5, color: gedempt, fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 4),
        child,
      ],
    ),
  );
}

class _PlusMin extends StatelessWidget {
  const _PlusMin({
    required this.icoon,
    required this.tip,
    required this.accent,
    required this.gevuld,
    required this.onTap,
  });
  final IconData icoon;
  final String tip;
  final Color accent;
  final bool gevuld;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: gevuld ? accent : zacht(accent),
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox(
        width: 30,
        height: 30,
        child: Icon(icoon, size: 17, color: gevuld ? Colors.white : accent, semanticLabel: tip),
      ),
    ),
  );
}

class _PilKnop extends StatelessWidget {
  const _PilKnop({
    required this.tekst,
    required this.icoon,
    required this.actief,
    required this.accent,
    required this.onTap,
  });
  final String tekst;
  final IconData icoon;
  final bool actief;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: actief ? accent.withValues(alpha: 0.75) : Colors.transparent,
    borderRadius: BorderRadius.circular(21),
    child: InkWell(
      borderRadius: BorderRadius.circular(21),
      onTap: onTap,
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icoon, size: 18, color: actief ? Colors.white : inkt),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                tekst,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: actief ? Colors.white : inkt, fontSize: 14, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
