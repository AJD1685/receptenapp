/// Standaardcategorieën en voorbeeldrecepten.
library;

import 'models.dart';

const standaardCategorieen = <Category>[
  Category(id: 'hoofdgerecht', naam: 'Hoofdgerecht', volgorde: 0),
  Category(id: 'slowcooker', naam: 'Slowcooker', volgorde: 1),
  Category(id: 'ontbijt', naam: 'Ontbijt', volgorde: 2),
  Category(id: 'lunch', naam: 'Lunch', volgorde: 3),
  Category(id: 'salades', naam: 'Salades', volgorde: 4),
  Category(id: 'soepen', naam: 'Soepen', volgorde: 5),
  Category(id: 'nagerecht', naam: 'Nagerecht', volgorde: 6),
  Category(id: 'snacks', naam: 'Snacks', volgorde: 7),
  Category(id: 'hoofdgerecht-pasta', naam: 'Pasta', parentId: 'hoofdgerecht', volgorde: 10),
  Category(id: 'hoofdgerecht-rijst', naam: 'Rijstgerecht', parentId: 'hoofdgerecht', volgorde: 11),
  Category(id: 'hoofdgerecht-aardappel', naam: 'Aardappelgerecht', parentId: 'hoofdgerecht', volgorde: 12),
  Category(id: 'hoofdgerecht-oven', naam: 'Ovengerecht', parentId: 'hoofdgerecht', volgorde: 13),
  Category(id: 'hoofdgerecht-risotto', naam: 'Risotto', parentId: 'hoofdgerecht', volgorde: 14),
  Category(id: 'hoofdgerecht-stoof', naam: 'Stoof', parentId: 'hoofdgerecht', volgorde: 15),
];

List<Recipe> voorbeeldRecepten() => [
      Recipe(
        naam: 'Pasta puttanesca',
        categorieId: 'hoofdgerecht',
        subcategorieId: 'hoofdgerecht-pasta',
        personen: 4,
        tijdSnijden: 5,
        tijdKoken: 10,
        ingredienten: const [
          Ingredient(hoeveelheid: 4, eenheid: 'el', naam: 'olijfolie'),
          Ingredient(hoeveelheid: 25, eenheid: 'g', naam: 'boter'),
          Ingredient(hoeveelheid: 2, eenheid: 'teentjes', naam: 'knoflook'),
          Ingredient(hoeveelheid: 4, naam: 'ansjovisfilets'),
          Ingredient(hoeveelheid: 450, eenheid: 'g', naam: 'pruimtomaten, in stukjes'),
          Ingredient(hoeveelheid: 1, eenheid: 'el', naam: 'tomatenpuree'),
          Ingredient(hoeveelheid: 75, eenheid: 'g', naam: 'zwarte olijven'),
          Ingredient(hoeveelheid: 1, eenheid: 'el', naam: 'kappertjes'),
          Ingredient(hoeveelheid: 400, eenheid: 'g', naam: 'spaghetti of andere pasta'),
          Ingredient(naam: 'Parmezaanse kaas, naar smaak'),
        ],
        stappen: const [
          'Kook de pasta beetgaar volgens de aanwijzingen op de verpakking.',
          'Verhit de olie en de boter in een aparte pan. Bak de knoflook en ansjovis 3–4 minuten zachtjes mee.',
          'Voeg de tomaten, tomatenpuree, olijven en kappertjes toe en laat 7–8 minuten pruttelen. Roer af en toe.',
          'Giet de pasta af, schep door de saus en serveer met versgeraspte Parmezaanse kaas.',
        ],
        lekkerErbij: 'Rucolasalade met citroen en een stuk knoflookbrood.',
        bron: 'Voorbeeldrecept',
        voeding: const {'energie': 459, 'vet': 20.9, 'koolhydraten': 54.9, 'eiwit': 14},
      ),
      Recipe(
        naam: 'Pulled pork',
        categorieId: 'slowcooker',
        personen: 6,
        tijdSnijden: 15,
        tijdKoken: 480,
        ingredienten: const [
          Ingredient(hoeveelheid: 1.5, eenheid: 'kg', naam: 'varkensschouder'),
          Ingredient(hoeveelheid: 2, naam: 'uien, in ringen'),
          Ingredient(hoeveelheid: 3, eenheid: 'teentjes', naam: 'knoflook'),
          Ingredient(hoeveelheid: 2, eenheid: 'el', naam: 'gerookt paprikapoeder'),
          Ingredient(hoeveelheid: 250, eenheid: 'ml', naam: 'barbecuesaus'),
        ],
        stappen: const [
          'Wrijf het vlees in met paprikapoeder, zout en peper.',
          'Leg de uien en knoflook onderin de slowcooker en het vlees erop. Giet de helft van de barbecuesaus erover.',
          'Gaar 8 uur op de stand laag.',
          'Trek het vlees met twee vorken uit elkaar en meng met de rest van de saus.',
        ],
        lekkerErbij: 'Briochebroodjes, koolsalade en augurk.',
        bron: 'Voorbeeldrecept',
      ),
      Recipe(
        naam: 'Pannenkoeken',
        categorieId: 'ontbijt',
        personen: 4,
        tijdSnijden: 5,
        tijdBakken: 20,
        ingredienten: const [
          Ingredient(hoeveelheid: 250, eenheid: 'g', naam: 'bloem'),
          Ingredient(hoeveelheid: 500, eenheid: 'ml', naam: 'melk'),
          Ingredient(hoeveelheid: 2, naam: 'eieren'),
          Ingredient(naam: 'boter om in te bakken'),
        ],
        stappen: const [
          'Klop bloem, melk, eieren en een snuf zout tot een glad beslag.',
          'Bak in een hete pan met een klontje boter dunne pannenkoeken.',
        ],
        bron: 'Voorbeeldrecept',
      ),
    ];
