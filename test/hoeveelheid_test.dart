import 'package:flutter_test/flutter_test.dart';
import 'package:receptenapp/data/hoeveelheid.dart';
import 'package:receptenapp/data/models.dart';

void main() {
  group('hoeveelheid tonen en omrekenen', () {
    test('hele getallen en grammen', () {
      expect(hoeveelheidTekst(const Ingredient(hoeveelheid: 400, eenheid: 'g', naam: 'pasta')), '400 g');
      expect(hoeveelheidTekst(const Ingredient(hoeveelheid: 3, naam: 'uien')), '3');
      expect(hoeveelheidTekst(const Ingredient(naam: 'zout')), '');
    });

    test('4 naar 5 personen', () {
      const f = 5 / 4;
      expect(hoeveelheidTekst(const Ingredient(hoeveelheid: 400, eenheid: 'g', naam: 'x'), f), '500 g');
      expect(
        hoeveelheidTekst(const Ingredient(hoeveelheid: 25, eenheid: 'g', naam: 'x'), f),
        '30 g',
        reason: '31,25 g afgerond op vijftal',
      );
      expect(hoeveelheidTekst(const Ingredient(hoeveelheid: 2, eenheid: 'el', naam: 'x'), f), '2½ el');
    });

    test('breuken bij halveren', () {
      expect(hoeveelheidTekst(const Ingredient(hoeveelheid: 1, eenheid: 'el', naam: 'x'), 0.5), '½ el');
      expect(hoeveelheidTekst(const Ingredient(hoeveelheid: 1.5, eenheid: 'kg', naam: 'x')), '1½ kg');
      expect(hoeveelheidTekst(const Ingredient(hoeveelheid: 3, naam: 'x'), 0.25), '¾');
      expect(getalTekst(1 / 3, ''), '0,3');
    });
  });

  group('tekst lezen', () {
    test('getallen', () {
      expect(leesGetal('2'), 2);
      expect(leesGetal('1,5'), 1.5);
      expect(leesGetal('1/2'), 0.5);
      expect(leesGetal('½'), 0.5);
      expect(leesGetal('1½'), 1.5);
      expect(leesGetal('1 1/2'), 1.5);
      expect(leesGetal('veel'), isNull);
    });

    test('hoeveelheidsveld', () {
      final a = leesHoeveelheid('200 g');
      expect(a.hoeveelheid, 200);
      expect(a.eenheid, 'g');
      final b = leesHoeveelheid('½ el');
      expect(b.hoeveelheid, 0.5);
      expect(b.eenheid, 'el');
      final c = leesHoeveelheid('snufje');
      expect(c.hoeveelheid, isNull);
      expect(c.eenheid, 'snufje');
    });

    test('ingrediëntregels', () {
      final a = leesIngredientRegel('400 g spaghetti');
      expect([a.hoeveelheid, a.eenheid, a.naam], [400, 'g', 'spaghetti']);
      final b = leesIngredientRegel('- 2 teentjes knoflook, geperst');
      expect([b.hoeveelheid, b.eenheid, b.naam], [2, 'teentjes', 'knoflook, geperst']);
      final c = leesIngredientRegel('3 uien');
      expect([c.hoeveelheid, c.eenheid, c.naam], [3, '', 'uien']);
      final d = leesIngredientRegel('zout naar smaak');
      expect([d.hoeveelheid, d.naam], [null, 'zout naar smaak']);
      final e = leesIngredientRegel('1/2 el kappertjes');
      expect([e.hoeveelheid, e.eenheid, e.naam], [0.5, 'el', 'kappertjes']);
      final f = leesIngredientRegel('250g bloem');
      expect([f.hoeveelheid, f.eenheid, f.naam], [250, 'g', 'bloem']);
    });

    test('stappen plakken', () {
      expect(leesStappen('1. Kook de pasta.\n\nStap 2: Maak de saus.\n3) Serveer.'), [
        'Kook de pasta.',
        'Maak de saus.',
        'Serveer.',
      ]);
    });
  });
}
