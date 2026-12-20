import 'package:flutter_test/flutter_test.dart';
import 'package:receptenapp/data/engels.dart';
import 'package:receptenapp/data/hoeveelheid.dart';
import 'package:receptenapp/data/importeren.dart';

String _lees(String regel) {
  final i = leesIngredientRegel(regel);
  return '${hoeveelheidTekst(i)}|${i.naam}';
}

/// Nepvertaler: zet "NL:" voor elke zin, zodat te zien is wat er langs de vertaler ging.
Future<List<String>> _nep(List<String> z) async => [for (final s in z) 'NL:$s'];

Future<List<String>> _namen(List<String> regels) async {
  final c = Concept(ingredienten: [for (final r in regels) leesIngredientRegel(r)]);
  await vertaalConcept(c, _nep);
  return [for (final i in c.ingredienten) '${hoeveelheidTekst(i)}|${i.naam}'];
}

void main() {
  test('Engelse maten komen in het hoeveelheidsveld', () {
    expect(_lees('8 tbsp Dark soy sauce'), '8 el|Dark soy sauce');
    expect(_lees('1 tbsp. Cornflour'), '1 el|Cornflour');
    expect(_lees('2 tbps honey'), '2 el|honey');
    expect(_lees('1/2 tsp Chilli flakes'), '½ tl|Chilli flakes');
    expect(_lees('1½ Teaspoons salt'), '1½ tl|salt');
    expect(_lees('1⁄2 cup milk'), '½ kop|milk');
    expect(_lees('1 to 2 tablespoons oil'), '1½ el|oil');
    expect(_lees('4 Cloves Garlic'), '4 teentjes|Garlic');
    expect(_lees('a pinch of salt'), '1 snufje|salt');
    expect(_lees('5 cloves'), '5|cloves');
  });

  test('ponden en ounces worden grammen', () {
    expect(_lees('2 lbs ground beef'), '900 g|ground beef');
    expect(_lees('8 oz mushrooms'), '225 g|mushrooms');
    expect(_lees('1 lb / 500g beef'), '500 g|beef');
    expect(_lees('1 cup (240 ml) milk'), '240 ml|milk');
    expect(_lees('1 (14 oz) can coconut milk'), '1 blik|coconut milk (390 g)');
    expect(_lees('2 400g tins chopped tomatoes'), '2 blikken|chopped tomatoes (400 g)');
    expect(_lees('1 stick unsalted butter'), '115 g|unsalted butter');
  });

  test('Nederlandse regels blijven gelijk', () {
    expect(_lees('2 el olijfolie'), '2 el|olijfolie');
    expect(_lees('1 blik tomaten'), '1 blik|tomaten');
    expect(_lees('2 uien of sjalotten'), '2|uien of sjalotten');
  });

  test('ingrediënten via de woordenlijst, de rest via de vertaler', () async {
    expect(
      await _namen([
        '1 kg Boneless, skinless chicken thighs (See notes.)',
        '4 Cloves Garlic (peeled and crushed, see notes.)',
        '2 tsp Fresh ginger (See notes.)',
        '2 tbsp Oyster sauce (Optional. See notes.)',
        '1 tbsp Cornflour (See notes)',
        'Chopped spring onions',
        'Salt and pepper, to taste',
        '2 cups warm water',
        '1 (14 oz) can coconut milk',
        '3 tbsp gochujang paste',
      ]),
      [
        '1 kg|kippendijen zonder bot en vel',
        '4 teentjes|knoflook (gepeld en geperst)',
        '2 tl|verse gember',
        '2 el|oestersaus (optioneel)',
        '1 el|maïzena',
        '|gehakte bosuitjes',
        '|zout en peper, naar smaak',
        '2 koppen|warm water',
        '1 blik|kokosmelk (390 g)',
        '3 el|NL:Gochujang paste',
      ],
    );
  });

  test('titel en stappen per zin, afkortingen en Fahrenheit omgezet', () async {
    final c = Concept(
      naam: 'Sticky Chicken {with Rice}',
      stappen: ['Heat the oven to 350°F. Add 2 tbsp oil and stir.', 'Bake at 180°C/350°F for 10 minutes.'],
    );
    await vertaalConcept(c, _nep);
    expect(c.naam, 'NL:Sticky chicken with rice');
    expect(c.stappen, [
      'NL:Heat the oven to 180 °C. NL:Add 2 tablespoons oil and stir.',
      'NL:Bake at 180 °C for 10 minutes.',
    ]);
  });

  test('lastige keukenzinnen worden eerst simpeler Engels', () {
    expect(
      voorbereid('Put the lid on and cook on HIGH for 4 hour or LOW for at least 6 hours.'),
      'Put the lid on. Cook on high for 4 hour or on low for at least 6 hours.',
    );
    expect(
      voorbereid('Put everything APART FROM the cornflour (corn starch in the US), into the slow cooker (crock pot).'),
      'Put everything except the cornstarch into the slowcooker.',
    );
    expect(voorbereid('Season with salt and pepper.'), 'Add salt and pepper.');
    expect(nabewerkt('Doe het maizena in de traagschokker.'), 'Doe de maïzena in de slowcooker.');
    expect(nabewerkt('Verwarm de oven voor op 200 ° C.'), 'Verwarm de oven voor op 200 °C.');
  });

  test('eetlepels en theelepels worden el en tl', () {
    expect(_lees('2 eetlepels kaneelsuiker'), '2 el|kaneelsuiker');
    expect(_lees('1 theelepel zout'), '1 tl|zout');
  });

  test('Engels herkennen', () {
    Concept c(String naam, List<String> ing, List<String> stap) =>
        Concept(naam: naam, ingredienten: [for (final i in ing) leesIngredientRegel(i)], stappen: stap);
    expect(isEngels(c('Honey chicken', ['2 tbsp honey', '1 onion'], ['Add the honey and stir until smooth.'])), isTrue);
    expect(isEngels(c('Salad', ['2 onions', '1 cucumber', '2 tbsp olive oil'], [])), isTrue);
    expect(
      isEngels(c('Slow cooker chicken', ['2 el honing', 'water'], ['Voeg de kip toe en roer het goed.'])),
      isFalse,
    );
    expect(isEngels(c('Cheddar ham broccoli', ['water', 'ham', 'broccoli', 'cheddar', 'oregano'], [])), isFalse);
  });
}
