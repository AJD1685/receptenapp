import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:receptenapp/data/kiezer.dart';
import 'package:receptenapp/data/models.dart';
import 'package:receptenapp/data/seed.dart';

void main() {
  final recepten = voorbeeldRecepten();
  Recipe naam(String n) => recepten.firstWhere((r) => r.naam == n);

  test('vlees, vis of vega herkennen', () {
    expect(soortVan(naam('Pulled pork')), VleesVisVega.vlees);
    expect(soortVan(naam('Pasta puttanesca')), VleesVisVega.vis, reason: 'ansjovis');
    expect(soortVan(naam('Pannenkoeken')), VleesVisVega.vega);
    Recipe met(String i) => Recipe(
      naam: 'x',
      categorieId: 'x',
      ingredienten: [Ingredient(naam: i)],
    );
    expect(soortVan(met('champignons')), VleesVisVega.vega, reason: 'ham zit niet in champignon');
    expect(soortVan(met('kipfilet in reepjes')), VleesVisVega.vlees);
    expect(soortVan(met('gerookte zalm')), VleesVisVega.vis);
    expect(soortVan(met('ontbijtkoek')), VleesVisVega.vega);
    expect(soortVan(met('lamsrack')), VleesVisVega.vlees);
    expect(soortVan(met('kaas')), VleesVisVega.vega);
  });

  test('filteren op soort, tijd en ingrediënt', () {
    expect(passendeRecepten(recepten, const Wensen(categorieId: 'hoofdgerecht-pasta')).single.naam, 'Pasta puttanesca');
    expect(passendeRecepten(recepten, const Wensen(maxMinuten: 20)).map((r) => r.naam), ['Pasta puttanesca']);
    expect(passendeRecepten(recepten, const Wensen(soort: VleesVisVega.vega)).single.naam, 'Pannenkoeken');
    expect(passendeRecepten(recepten, const Wensen(categorieId: 'soepen')), isEmpty);
  });

  test('afwisseling: favorieten en niet recent gepland', () {
    final fav = [for (final r in recepten) r.naam == 'Pulled pork' ? r.copyWith(favoriet: true) : r];
    expect(passendeRecepten(fav, const Wensen(afwisseling: Afwisseling.favorieten)).single.naam, 'Pulled pork');
    final recent = {naam('Pasta puttanesca').id};
    expect(
      passendeRecepten(recepten, const Wensen(afwisseling: Afwisseling.nietRecent), recentGepland: recent),
      hasLength(2),
    );
  });

  test('willekeurig kiezen geeft liefst een ander recept', () {
    for (var i = 0; i < 20; i++) {
      expect(kiesWillekeurig(recepten, vorige: recepten.first.id, random: Random(i))!.id, isNot(recepten.first.id));
    }
    expect(kiesWillekeurig(const []), isNull);
    expect(kiesWillekeurig([recepten.first], vorige: recepten.first.id), recepten.first);
  });
}
