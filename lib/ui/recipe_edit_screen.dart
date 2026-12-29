import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/hoeveelheid.dart';
import '../data/models.dart';
import '../theme.dart';
import 'categorie_icoon.dart';
import 'recipe_detail_screen.dart';
import 'scherm.dart';
import '../data/fotozoeker.dart';
import 'foto_kiezer.dart';

const _achtergrond = Color(0xFFF7F8F9);

class _IngRegel {
  _IngRegel([Ingredient? i])
    : hoeveel = TextEditingController(text: i == null ? '' : hoeveelheidTekst(i)),
      naam = TextEditingController(text: i?.naam ?? '');
  final key = UniqueKey();
  final TextEditingController hoeveel;
  final TextEditingController naam;

  bool get leeg => hoeveel.text.trim().isEmpty && naam.text.trim().isEmpty;

  Ingredient naarIngredient() {
    final h = leesHoeveelheid(hoeveel.text);
    final n = naam.text.trim();
    if (h.hoeveelheid == null && h.eenheid.isNotEmpty) {
      // Bijv. "snufje" zonder getal: hoort bij de naam.
      return Ingredient(naam: '${h.eenheid} $n'.trim());
    }
    return Ingredient(hoeveelheid: h.hoeveelheid, eenheid: h.eenheid, naam: n);
  }

  void dispose() {
    hoeveel.dispose();
    naam.dispose();
  }
}

class _StapRegel {
  _StapRegel([String tekst = '']) : tekst = TextEditingController(text: tekst);
  final key = UniqueKey();
  final TextEditingController tekst;
}

/// Recept toevoegen of bewerken: foto, naam, categorie, tijden,
/// ingrediënten, bereidingsstappen, "Lekker erbij" en bron.
class RecipeEditScreen extends StatefulWidget {
  const RecipeEditScreen({
    super.key,
    this.recept,
    this.categorieId,
    this.subcategorieId,
    this.voorstel,
    this.voorstelFoto,
  });

  /// Het recept om te bewerken; null voor een nieuw recept.
  final Recipe? recept;

  /// Voorgekozen categorie bij een nieuw recept.
  final String? categorieId;
  final String? subcategorieId;

  /// Een geïmporteerd recept om te controleren; wordt een nieuw recept.
  final Recipe? voorstel;

  /// De foto bij [voorstel], bijvoorbeeld de afbeelding van de website.
  final Uint8List? voorstelFoto;

  @override
  State<RecipeEditScreen> createState() => _RecipeEditScreenState();
}

class _RecipeEditScreenState extends State<RecipeEditScreen> {
  late final AppState _state = context.read<AppState>();
  late final TextEditingController _naam, _personen, _snijden, _koken, _bakken, _erbij, _bron;
  late String _categorie;
  String? _sub;
  late List<_IngRegel> _ingredienten;
  late List<_StapRegel> _stappen;
  Uint8List? _foto;
  bool _fotoGewijzigd = false;
  FotoBron? _fotoBron;
  late String _begin;
  bool _naamFout = false;

  bool get _nieuw => widget.recept == null;

  @override
  void initState() {
    super.initState();
    final r = widget.recept ?? widget.voorstel;
    String tal(int v) => v == 0 ? '' : '$v';
    _naam = TextEditingController(text: r?.naam ?? '');
    _personen = TextEditingController(text: '${r?.personen ?? 4}');
    _snijden = TextEditingController(text: tal(r?.tijdSnijden ?? 0));
    _koken = TextEditingController(text: tal(r?.tijdKoken ?? 0));
    _bakken = TextEditingController(text: tal(r?.tijdBakken ?? 0));
    _erbij = TextEditingController(text: r?.lekkerErbij ?? '');
    _bron = TextEditingController(text: r?.bron ?? '');
    final hoofd = _state.hoofdcategorieen;
    _categorie = r?.categorieId ?? widget.categorieId ?? (hoofd.isEmpty ? '' : hoofd.first.id);
    _sub = r == null ? widget.subcategorieId : r.subcategorieId;
    _ingredienten = [for (final i in r?.ingredienten ?? const <Ingredient>[]) _IngRegel(i)];
    if (_ingredienten.isEmpty) _ingredienten = [_IngRegel(), _IngRegel(), _IngRegel()];
    _stappen = [for (final s in r?.stappen ?? const <String>[]) _StapRegel(s)];
    if (_stappen.isEmpty) _stappen = [_StapRegel()];
    _foto = widget.recept == null ? widget.voorstelFoto : _state.foto(r!.id);
    _fotoGewijzigd = widget.recept == null && _foto != null;
    _fotoBron = widget.recept == null ? null : _state.fotoBronnen[r!.id];
    // Een import is nog niet bewaard: bij teruggaan altijd eerst vragen.
    _begin = widget.voorstel != null ? '' : _momentopname();
    for (final c in [_snijden, _koken, _bakken]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_naam, _personen, _snijden, _koken, _bakken, _erbij, _bron]) {
      c.dispose();
    }
    for (final i in _ingredienten) {
      i.dispose();
    }
    for (final s in _stappen) {
      s.tekst.dispose();
    }
    super.dispose();
  }

  String _momentopname() => [
    _naam.text,
    _personen.text,
    _snijden.text,
    _koken.text,
    _bakken.text,
    _erbij.text,
    _bron.text,
    _categorie,
    _sub,
    _fotoGewijzigd,
    for (final i in _ingredienten) '${i.hoeveel.text}|${i.naam.text}',
    for (final s in _stappen) s.tekst.text,
  ].join('\u0001');

  bool get _gewijzigd => _momentopname() != _begin;

  int _getal(TextEditingController c) => int.tryParse(c.text.trim()) ?? 0;

  Future<bool> _magWeg() async {
    if (!_gewijzigd) return true;
    final weg = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(widget.voorstel != null ? 'Recept niet bewaren?' : 'Wijzigingen weggooien?'),
        content: Text(
          widget.voorstel != null
              ? 'Het geïmporteerde recept wordt dan niet toegevoegd.'
              : 'Wat je hebt aangepast wordt niet bewaard.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Verder bewerken')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Weggooien')),
        ],
      ),
    );
    return weg ?? false;
  }

  Future<void> _annuleer() async {
    if (await _magWeg() && mounted) Navigator.of(context).pop();
  }

  Future<void> _opslaan() async {
    final naam = _naam.text.trim();
    if (naam.isEmpty) {
      setState(() => _naamFout = true);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Geef het recept eerst een naam.')));
      return;
    }
    final oud = widget.recept;
    final recept = Recipe(
      id: oud?.id,
      naam: naam,
      categorieId: _categorie,
      subcategorieId: _sub,
      personen: _getal(_personen).clamp(1, 99),
      tijdSnijden: _getal(_snijden),
      tijdKoken: _getal(_koken),
      tijdBakken: _getal(_bakken),
      ingredienten: [
        for (final i in _ingredienten)
          if (!i.leeg) i.naarIngredient(),
      ],
      stappen: [
        for (final s in _stappen)
          if (s.tekst.text.trim().isNotEmpty) s.tekst.text.trim(),
      ],
      lekkerErbij: _erbij.text.trim(),
      bron: _bron.text.trim(),
      favoriet: oud?.favoriet ?? false,
      voeding: oud?.voeding ?? const {},
      aangemaakt: oud?.aangemaakt,
      gewijzigd: DateTime.now(),
    );
    await _state.bewaar(recept);
    if (_fotoGewijzigd) await _state.zetFoto(recept.id, _foto, bron: _fotoBron);
    // Nieuw recept zonder foto: op de achtergrond een passende foto zoeken.
    if (_nieuw && _foto == null) unawaited(_state.zoekFotoVoor(recept.id).catchError((_) => false));
    if (!mounted) return;
    if (_nieuw) {
      Navigator.of(context).pushReplacement(scherm('Recept: ${recept.naam}', RecipeDetailScreen(receptId: recept.id)));
    } else {
      Navigator.of(context).pop();
    }
  }

  Future<void> _zoekFoto() async {
    final naam = _naam.text.trim();
    final keuze = await kiesOnlineFoto(context, zoekterm: naam.isEmpty ? 'gerecht' : naam);
    if (keuze == null || !mounted) return;
    setState(() {
      _foto = keuze.$1;
      _fotoBron = keuze.$2;
      _fotoGewijzigd = true;
    });
  }

  Future<void> _kiesFoto(ImageSource bron) async {
    try {
      final bestand = await ImagePicker().pickImage(source: bron, maxWidth: 1400, maxHeight: 1400, imageQuality: 80);
      if (bestand == null) return;
      final bytes = await bestand.readAsBytes();
      setState(() {
        _foto = bytes;
        _fotoBron = null;
        _fotoGewijzigd = true;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('De foto kon niet worden geopend.')));
    }
  }

  Future<void> _plakIngredienten() async {
    final tekst = await _plakDialoog(
      'Plak hele lijst',
      'Eén ingrediënt per regel, bijvoorbeeld:\n400 g spaghetti\n2 teentjes knoflook\nzout naar smaak',
    );
    if (tekst == null) return;
    final nieuw = [
      for (final r in tekst.split('\n'))
        if (r.trim().isNotEmpty) _IngRegel(leesIngredientRegel(r)),
    ];
    if (nieuw.isEmpty) return;
    setState(() {
      _ingredienten.removeWhere((i) => i.leeg);
      _ingredienten.addAll(nieuw);
    });
  }

  Future<void> _plakStappen() async {
    final tekst = await _plakDialoog(
      'Plak bereiding',
      'Elke regel of alinea wordt een stap. Nummers zoals "1." worden weggehaald.',
    );
    if (tekst == null) return;
    final nieuw = [for (final s in leesStappen(tekst)) _StapRegel(s)];
    if (nieuw.isEmpty) return;
    setState(() {
      _stappen.removeWhere((s) => s.tekst.text.trim().isEmpty);
      _stappen.addAll(nieuw);
    });
  }

  Future<String?> _plakDialoog(String titel, String uitleg) {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titel),
        content: SizedBox(
          width: 400,
          child: TextField(
            controller: c,
            autofocus: true,
            minLines: 6,
            maxLines: 12,
            decoration: InputDecoration(hintText: uitleg, hintMaxLines: 6),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuleren')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Toevoegen')),
        ],
      ),
    );
  }

  Future<void> _verwijder() async {
    final r = widget.recept!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(r.naam),
        content: const Text('Weet je zeker dat je het recept wilt verwijderen?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annuleren')),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFB42318)),
            child: const Text('Verwijderen'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _state.verwijder(r.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final accent = state.accent;
    final subs = state.subcategorieenVan(_categorie);
    if (_sub != null && !subs.any((s) => s.id == _sub)) _sub = null;
    final totaal = _getal(_snijden) + _getal(_koken) + _getal(_bakken);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _annuleer();
      },
      child: Scaffold(
        backgroundColor: _achtergrond,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          leadingWidth: 104,
          leading: TextButton(
            onPressed: _annuleer,
            style: TextButton.styleFrom(foregroundColor: gedempt),
            child: const Text('Annuleren', style: TextStyle(fontSize: 15)),
          ),
          centerTitle: true,
          title: Text(
            widget.voorstel != null ? 'Controleren' : (_nieuw ? 'Nieuw recept' : 'Bewerken'),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          actions: [
            if (!_nieuw)
              IconButton(
                onPressed: _verwijder,
                tooltip: 'Recept verwijderen',
                icon: const Icon(Icons.delete_outline, color: Color(0xFFB42318)),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton(
                onPressed: _opslaan,
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                child: const Text('Opslaan', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: Color(0xFFE9ECEE)),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _Blok(
              children: [
                Row(
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: BoxDecoration(color: tegelKleur(accent), borderRadius: BorderRadius.circular(14)),
                      clipBehavior: Clip.antiAlias,
                      child: _foto != null
                          ? Image.memory(_foto!, fit: BoxFit.cover)
                          : Center(
                              child: CategorieIcoon(categorieId: _categorie, accent: accent, grootte: 52),
                            ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _KleineKnop(
                            tekst: 'Eigen foto',
                            icoon: Icons.photo_library_outlined,
                            accent: accent,
                            omlijnd: true,
                            onTap: () => _kiesFoto(ImageSource.gallery),
                          ),
                          _KleineKnop(
                            tekst: _fotoBron != null ? 'Andere foto zoeken' : 'Foto zoeken',
                            icoon: Icons.image_search,
                            accent: accent,
                            onTap: _zoekFoto,
                          ),
                          if (!kIsWeb)
                            _KleineKnop(
                              tekst: 'Camera',
                              icoon: Icons.photo_camera_outlined,
                              accent: accent,
                              onTap: () => _kiesFoto(ImageSource.camera),
                            ),
                          if (_foto != null)
                            _KleineKnop(
                              tekst: 'Weghalen',
                              icoon: Icons.hide_image_outlined,
                              accent: accent,
                              onTap: () => setState(() {
                                _foto = null;
                                _fotoBron = null;
                                _fotoGewijzigd = true;
                              }),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                _Veld(
                  label: 'Naam',
                  child: TextField(
                    controller: _naam,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) {
                      if (_naamFout) setState(() => _naamFout = false);
                    },
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Bijv. Pasta puttanesca',
                      errorText: _naamFout ? 'Vul een naam in' : null,
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Veld(
                        label: 'Categorie',
                        child: DropdownButtonFormField<String>(
                          initialValue: state.categorie(_categorie) == null ? null : _categorie,
                          isExpanded: true,
                          decoration: const InputDecoration(isDense: true),
                          items: [
                            for (final c in state.hoofdcategorieen)
                              DropdownMenuItem(
                                value: c.id,
                                child: Text(c.naam, overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (v) => setState(() {
                            _categorie = v ?? _categorie;
                            _sub = null;
                          }),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _Veld(
                        label: 'Subcategorie',
                        child: DropdownButtonFormField<String?>(
                          key: ValueKey(_categorie),
                          initialValue: _sub,
                          isExpanded: true,
                          decoration: const InputDecoration(isDense: true),
                          items: [
                            DropdownMenuItem<String?>(
                              value: null,
                              child: Text(subs.isEmpty ? '–' : 'Geen', style: const TextStyle(color: gedempt)),
                            ),
                            for (final s in subs)
                              DropdownMenuItem<String?>(
                                value: s.id,
                                child: Text(s.naam, overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: subs.isEmpty ? null : (v) => setState(() => _sub = v),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    for (final (i, (label, c)) in [
                      ('Personen', _personen),
                      ('Snijden', _snijden),
                      ('Koken', _koken),
                      ('Bakken', _bakken),
                    ].indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: _Veld(
                          label: label,
                          child: TextField(
                            controller: c,
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            decoration: InputDecoration(isDense: true, hintText: i == 0 ? null : '0'),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Tijden in minuten. Totale bereidingstijd: '),
                      TextSpan(
                        text: tijdTekst(totaal),
                        style: const TextStyle(color: inkt, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 13, color: gedempt),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _Blok(
              children: [
                _Kop(titel: 'Ingrediënten', knop: 'Plak hele lijst', onKnop: _plakIngredienten),
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: _ingredienten.length,
                  onReorderItem: (van, naar) => setState(() {
                    _ingredienten.insert(naar, _ingredienten.removeAt(van));
                  }),
                  itemBuilder: (_, i) {
                    final r = _ingredienten[i];
                    return Padding(
                      key: r.key,
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          ReorderableDragStartListener(
                            index: i,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 2, vertical: 8),
                              child: Icon(Icons.drag_indicator, color: Color(0xFFB0B8BF), semanticLabel: 'Verslepen'),
                            ),
                          ),
                          const SizedBox(width: 4),
                          SizedBox(
                            width: 84,
                            child: TextField(
                              key: const ValueKey('hoeveelheid'),
                              controller: r.hoeveel,
                              style: TextStyle(fontWeight: FontWeight.w600, color: accent),
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: TextField(
                              controller: r.naam,
                              decoration: const InputDecoration(
                                isDense: true,
                                hintText: 'Ingrediënt',
                                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Verwijder ingrediënt',
                            icon: const Icon(Icons.close, size: 20, color: gedempt),
                            onPressed: () => setState(() => _ingredienten.removeAt(i).dispose()),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                _ToevoegKnop(
                  tekst: '+ Ingrediënt toevoegen',
                  accent: accent,
                  onTap: () => setState(() => _ingredienten.add(_IngRegel())),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _Blok(
              children: [
                _Kop(titel: 'Bereiding', knop: 'Plak bereiding', onKnop: _plakStappen),
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: _stappen.length,
                  onReorderItem: (van, naar) => setState(() {
                    _stappen.insert(naar, _stappen.removeAt(van));
                  }),
                  itemBuilder: (_, i) {
                    final s = _stappen[i];
                    return Padding(
                      key: s.key,
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ReorderableDragStartListener(
                            index: i,
                            child: Container(
                              width: 28,
                              height: 28,
                              margin: const EdgeInsets.only(top: 8),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: zacht(accent), shape: BoxShape.circle),
                              child: Text(
                                '${i + 1}',
                                style: TextStyle(color: accent, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: s.tekst,
                              minLines: 2,
                              maxLines: 8,
                              textCapitalization: TextCapitalization.sentences,
                              style: const TextStyle(fontSize: 14, height: 1.45),
                              decoration: InputDecoration(isDense: true, hintText: 'Stap ${i + 1}'),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Verwijder stap ${i + 1}',
                            icon: const Icon(Icons.close, size: 20, color: gedempt),
                            onPressed: () => setState(() => _stappen.removeAt(i).tekst.dispose()),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                _ToevoegKnop(
                  tekst: '+ Stap toevoegen',
                  accent: accent,
                  onTap: () => setState(() => _stappen.add(_StapRegel())),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _Blok(
              children: [
                _Veld(
                  label: 'Lekker erbij',
                  child: TextField(
                    controller: _erbij,
                    minLines: 2,
                    maxLines: 5,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Wat eet je erbij? Bijv. een frisse salade of stokbrood',
                    ),
                  ),
                ),
                _Veld(
                  label: 'Bron',
                  child: TextField(
                    controller: _bron,
                    decoration: const InputDecoration(isDense: true, hintText: 'Website, kookboek of persoon'),
                  ),
                ),
              ],
            ),
            if (!_nieuw) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _verwijder,
                style: TextButton.styleFrom(foregroundColor: const Color(0xFFB42318), minimumSize: const Size(0, 48)),
                child: const Text('Recept verwijderen', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Blok extends StatelessWidget {
  const _Blok({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 12), children[i]],
      ],
    ),
  );
}

class _Veld extends StatelessWidget {
  const _Veld({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(fontSize: 12, color: gedempt, fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 4),
      child,
    ],
  );
}

class _Kop extends StatelessWidget {
  const _Kop({required this.titel, required this.knop, required this.onKnop});
  final String titel;
  final String knop;
  final VoidCallback onKnop;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(titel, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      ),
      TextButton.icon(
        onPressed: onKnop,
        icon: const Icon(Icons.content_paste, size: 16),
        label: Text(knop),
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF3D4750),
          backgroundColor: const Color(0xFFF1F3F4),
          minimumSize: const Size(0, 34),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
    ],
  );
}

class _ToevoegKnop extends StatelessWidget {
  const _ToevoegKnop({required this.tekst, required this.accent, required this.onTap});
  final String tekst;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onTap,
    style: OutlinedButton.styleFrom(
      foregroundColor: accent,
      minimumSize: const Size.fromHeight(44),
      side: BorderSide(color: accent),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    ),
    child: Text(tekst),
  );
}

class _KleineKnop extends StatelessWidget {
  const _KleineKnop({
    required this.tekst,
    required this.icoon,
    required this.accent,
    required this.onTap,
    this.omlijnd = false,
  });
  final String tekst;
  final IconData icoon;
  final Color accent;
  final VoidCallback onTap;
  final bool omlijnd;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onTap,
    icon: Icon(icoon, size: 16),
    label: Text(tekst),
    style: OutlinedButton.styleFrom(
      foregroundColor: omlijnd ? accent : const Color(0xFF3D4750),
      backgroundColor: omlijnd ? Colors.white : const Color(0xFFF1F3F4),
      side: omlijnd ? BorderSide(color: accent) : BorderSide.none,
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
  );
}
