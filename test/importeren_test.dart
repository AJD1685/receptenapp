import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:receptenapp/data/importeren.dart';

// Opgeslagen pagina's van echte sites staan alleen lokaal (niet in de openbare repo,
// vanwege auteursrecht). Ontbreken ze, dan worden die tests overgeslagen.
String _voorbeeld(String naam) => File('test/voorbeelden/$naam').readAsStringSync();

Object _zonder(String naam) => File('test/voorbeelden/$naam').existsSync() ? false : 'test/voorbeelden/$naam ontbreekt';

void main() {
  group('websites (opgeslagen pagina\'s)', () {
    test('Leukerecepten', skip: _zonder('leukerecepten.html'), () {
      final c = uitHtml(_voorbeeld('leukerecepten.html'), bron: 'x')!;
      expect(c.naam, 'Pasta pesto met kip');
      expect(c.personen, 4);
      expect((c.tijdSnijden, c.tijdKoken), (10, 15));
      expect(c.ingredienten, hasLength(10));
      expect(c.ingredienten.first.hoeveelheid, 300);
      expect(c.ingredienten.first.eenheid, 'gr');
      expect(c.ingredienten.first.naam, 'pasta');
      expect(c.stappen.length, greaterThanOrEqualTo(3));
      expect(c.fotoUrl, startsWith('https://www.leukerecepten.nl/'));
    });

    test('24Kitchen', skip: _zonder('24kitchen.html'), () {
      final c = uitHtml(_voorbeeld('24kitchen.html'))!;
      expect(c.naam, 'Pasta carbonara');
      expect(c.ingredienten.map((i) => i.naam), contains('spaghetti'));
      expect(c.stappen, hasLength(7));
    });

    test('Lekker en Simpel', skip: _zonder('lekkerensimpel.html'), () {
      final c = uitHtml(_voorbeeld('lekkerensimpel.html'))!;
      expect(c.personen, 2);
      expect(c.ingredienten.where((i) => i.eenheid == 'teen').single.naam, 'knoflook');
      expect(c.stappen.length, greaterThanOrEqualTo(5));
    });

    test('pagina zonder recept', () {
      expect(uitHtml('<html><head><title>Nieuws</title></head><body><p>Hallo</p></body></html>'), isNull);
    });

    test('schema.org met @graph, HowToSection en ISO-tijden', () {
      final json = jsonEncode({
        '@graph': [
          {'@type': 'WebPage'},
          {
            '@type': ['Recipe'],
            'name': 'Stoof &amp; zo',
            'recipeYield': ['6', '6 porties'],
            'prepTime': 'PT20M',
            'totalTime': 'PT2H30M',
            'image': {'@type': 'ImageObject', 'url': 'https://x.nl/a.jpg'},
            'recipeIngredient': ['1 kg runderlappen', '2 uien', 'zout'],
            'recipeInstructions': [
              {
                '@type': 'HowToSection',
                'itemListElement': [
                  {'@type': 'HowToStep', 'text': 'Snijd het vlees.'},
                  {'@type': 'HowToStep', 'text': 'Stoof <b>2 uur</b>.'},
                ],
              },
            ],
          },
        ],
      });
      final c = uitHtml('<script type="application/ld+json">$json</script>')!;
      expect(c.naam, 'Stoof & zo');
      expect(c.personen, 6);
      expect((c.tijdSnijden, c.tijdKoken), (20, 130));
      expect(c.fotoUrl, 'https://x.nl/a.jpg');
      expect(c.ingredienten[0].eenheid, 'kg');
      expect(c.ingredienten[2].hoeveelheid, isNull);
      expect(c.stappen, ['Snijd het vlees.', 'Stoof 2 uur .']);
    });
  });

  group('tekst', () {
    test('met kopjes', () {
      final c = uitTekst('''
Kip uit de slowcooker
Voor 4 personen
Bereidingstijd: 15 min

Ingrediënten:
- 600 g kippendijen
- 2 el paprikapoeder
- 1 blik tomatenblokjes
Voor de saus:
- 1 ui

Bereiding:
1. Doe alles in de slowcooker.
2. Laat 6 uur garen op laag.
''');
      expect(c.naam, 'Kip uit de slowcooker');
      expect(c.personen, 4);
      expect(c.tijdKoken, 15);
      expect(c.ingredienten.map((i) => i.naam), ['kippendijen', 'paprikapoeder', 'tomatenblokjes', 'ui']);
      expect(c.stappen, ['Doe alles in de slowcooker.', 'Laat 6 uur garen op laag.']);
    });

    test('zonder kopjes, met emoji en hashtags', () {
      final c = uitTekst('''
🍝 Snelle pasta
🧅 1 ui
🍅 400 g tomaten
Snipper de ui en bak hem glazig in een beetje olie.
Voeg de tomaten toe en laat 10 minuten pruttelen.
#pasta #snel''');
      expect(c.naam, 'Snelle pasta');
      expect(c.ingredienten.map((i) => i.naam), ['ui', 'tomaten']);
      expect(c.stappen, hasLength(2));
    });
  });

  group('social media', () {
    test('TikTok-bijschrift zonder regeleinden', skip: _zonder('tiktok.json'), () {
      final j = jsonDecode(_voorbeeld('tiktok.json')) as Map;
      final c = uitSocial(titel: j['titel'], beschrijving: j['beschrijving'], spraak: j['spraak']);
      expect(c.naam, 'Pompoen-komkommercarpaccio');
      expect(c.personen, 4);
      expect(c.ingredienten.length, greaterThanOrEqualTo(11));
      expect(c.ingredienten.where((i) => i.naam == 'knoflook').single.eenheid, 'tenen');
      expect(c.stappen.where((s) => s.startsWith('Blancheer')), hasLength(1));
      expect(c.stappen.any((s) => s.contains('#')), isFalse);
    });

    test('zelfgeschreven bijschrift zonder regeleinden', () {
      const tekst =
          'Snelle tomatensoep | TOMATENSOEP  2 PERS - 20 MIN.  1 ui  2 tenen knoflook  500 g tomaten  '
          '400 ml bouillon  1. Snipper de ui en fruit hem met de knoflook 3 minuten.  '
          '2. Voeg de tomaten en bouillon toe en kook 15 minuten.  3. Pureer de soep glad.  #soep #recept';
      final c = uitSocial(titel: tekst, beschrijving: tekst);
      expect(c.naam, 'Tomatensoep');
      expect(c.personen, 2);
      expect(c.tijdKoken, 20);
      expect(c.ingredienten.map((i) => i.naam), ['ui', 'knoflook', 'tomaten', 'bouillon']);
      expect(c.stappen, hasLength(3));
    });

    test('Instagram-omschrijving', () {
      expect(bijschrift('1.234 vind-ik-leuks, 56 reacties - kok op 1 december 2026: "Lekker recept"'), 'Lekker recept');
      expect(bijschrift('Gewone tekst'), 'Gewone tekst');
    });

    test('platform en link herkennen', () {
      expect(platformVan(Uri.parse('https://vm.tiktok.com/ZNabc/')), Platform.tiktok);
      expect(platformVan(Uri.parse('https://www.instagram.com/reel/abc/')), Platform.instagram);
      expect(platformVan(Uri.parse('https://youtu.be/abc')), Platform.youtube);
      expect(platformVan(Uri.parse('https://www.leukerecepten.nl/x')), isNull);
      expect(
        eersteLink('Kijk dit! https://www.tiktok.com/@a/video/1?lang=nl.')!.toString(),
        'https://www.tiktok.com/@a/video/1?lang=nl',
      );
    });

    test('uitgeschreven spraak', () {
      final c = uitSpraak(
        'Je neemt 200 gram kipfilet en twee eetlepels olie. Bak de kip goudbruin. Dan doe je er een blik tomaten bij.',
      );
      expect(c.ingredienten.map((i) => (i.hoeveelheid, i.eenheid, i.naam)), [
        (200.0, 'gram', 'kipfilet'),
        (2.0, 'eetlepels', 'olie'),
        (1.0, 'blik', 'tomaten'),
      ]);
      expect(c.stappen, isNotEmpty);
    });
  });

  test('tijden en entiteiten', () {
    expect(minutenUitDuur('PT1H30M'), 90);
    expect(minutenUitDuur('P0DT0H45M'), 45);
    expect(minutenUitDuur('1 uur en 15 minuten'), 75);
    expect(ontsleutel('Cr&egrave;me &amp; br&#251;l&#xE9;e'), 'Crème & brûlée');
  });
}
