import 'package:flutter_test/flutter_test.dart';
import 'package:receptenapp/data/sync.dart';

const _std = 'https://receptenapp.duckdns.org';

void main() {
  test('code invullen: met of zonder streepje of spaties', () {
    final u = Uitnodiging.uitTekst('  K7P4-Q9XM ', standaardServer: _std)!;
    expect(u.code, 'K7P4-Q9XM');
    expect(u.server, _std);
    expect(Uitnodiging.uitTekst('k7p4 q9xm', standaardServer: _std)!.code, 'k7p4q9xm');
    expect(Uitnodiging.uitTekst('abc', standaardServer: _std), isNull);
    expect(Uitnodiging.uitTekst('', standaardServer: _std), isNull);
  });

  test('link plakken: met en zonder serveradres', () {
    final kort = Uitnodiging.uitTekst(
      'https://ajd1685.github.io/receptenapp/?uitnodiging=K7P4Q9XM',
      standaardServer: _std,
    )!;
    expect(kort.code, 'K7P4Q9XM');
    expect(kort.server, _std);
    final ander = Uitnodiging.uitLink(
      'https://ajd1685.github.io/receptenapp/?server=https%3A%2F%2Fander.duckdns.org&uitnodiging=ABCDEFGH',
      standaardServer: _std,
    )!;
    expect(ander.server, 'https://ander.duckdns.org');
    expect(Uitnodiging.uitLink('https://ajd1685.github.io/receptenapp/', standaardServer: _std), isNull);
  });

  test('herstellink uit de mail lezen', () {
    // {"email":"test@voorbeeld.nl"}
    const sleutel = 'x.eyJlbWFpbCI6InRlc3RAdm9vcmJlZWxkLm5sIn0.y';
    final h = HerstelLink.uitLink(
      'https://ajd1685.github.io/receptenapp/?server=https://ander.duckdns.org&herstel=$sleutel',
      standaardServer: _std,
    )!;
    expect(h.server, 'https://ander.duckdns.org');
    expect(h.sleutel, sleutel);
    expect(h.email, 'test@voorbeeld.nl');
    final kapot = HerstelLink.uitLink('https://x/?herstel=abc', standaardServer: _std)!;
    expect(kapot.server, _std);
    expect(kapot.email, '');
    expect(HerstelLink.uitLink('https://x/?recept=abc', standaardServer: _std), isNull);
  });

  test('code leesbaar tonen en link maken', () {
    const u = Uitnodiging(server: _std, code: 'K7P4Q9XM');
    expect(u.leesbaar, 'K7P4-Q9XM');
    expect(
      u.alsLink('https://ajd1685.github.io/receptenapp/', standaardServer: _std),
      'https://ajd1685.github.io/receptenapp/?uitnodiging=K7P4Q9XM',
    );
    const v = Uitnodiging(server: 'https://ander.duckdns.org', code: 'K7P4Q9XM');
    expect(v.alsLink('https://x/', standaardServer: _std), contains('server='));
  });

  test('serveradres netjes maken', () {
    expect(normaliseerServer('receptenapp.duckdns.org/'), _std);
    expect(normaliseerServer('http://127.0.0.1:8099'), 'http://127.0.0.1:8099');
  });
}
