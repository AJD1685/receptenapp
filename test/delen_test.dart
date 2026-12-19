import 'package:flutter_test/flutter_test.dart';
import 'package:receptenapp/data/delen.dart';
import 'package:receptenapp/data/models.dart';

void main() {
  const standaard = 'https://receptenapp.duckdns.org';
  const webapp = 'https://ajd1685.github.io/receptenapp/';

  test('deellink heen en terug', () {
    const link = DeelLink(server: standaard, id: 'abc123def456ghi');
    final tekst = link.alsLink(webapp, standaardServer: standaard);
    expect(tekst, '$webapp?recept=abc123def456ghi');
    final terug = DeelLink.uitLink(tekst, standaardServer: standaard)!;
    expect(terug.id, link.id);
    expect(terug.server, standaard);
  });

  test('andere server gaat mee in de link', () {
    const link = DeelLink(server: 'https://ander.example', id: 'abc123def456ghi');
    final terug = DeelLink.uitLink(link.alsLink(webapp, standaardServer: standaard), standaardServer: standaard)!;
    expect(terug.server, 'https://ander.example');
  });

  test('geen of rare id is geen deellink', () {
    expect(DeelLink.uitLink(webapp, standaardServer: standaard), isNull);
    expect(DeelLink.uitLink('$webapp?recept=../x', standaardServer: standaard), isNull);
  });

  test('categorie zoeken op naam bij de ontvanger', () {
    final r = Recipe(naam: 'Soep', categorieId: 'xyz', subcategorieId: 'sub1', personen: 2);
    final data = deelGegevens(r, categorieNaam: 'Soepen', subcategorieNaam: 'Heldere soep');
    expect(data.containsKey('favoriet'), isFalse);
    final g = GedeeldRecept(
      recept: Recipe.fromJson('x', data),
      categorieNaam: data['categorieNaam'] as String?,
      subcategorieNaam: data['subcategorieNaam'] as String?,
    );
    const cats = [
      Category(id: 'hoofdgerecht', naam: 'Hoofdgerecht'),
      Category(id: 'soepen', naam: 'Soepen'),
      Category(id: 's2', naam: 'Heldere soep', parentId: 'soepen'),
    ];
    final eigen = g.metCategorieUit(cats);
    expect(eigen.categorieId, 'soepen');
    expect(eigen.subcategorieId, 's2');
    expect(eigen.personen, 2);
    expect(eigen.id, isNot('x'));
  });
}
