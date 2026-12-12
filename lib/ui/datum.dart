/// Nederlandse dag- en maandnamen.
library;

const dagNamen = ['maandag', 'dinsdag', 'woensdag', 'donderdag', 'vrijdag', 'zaterdag', 'zondag'];
const maandNamen = [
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

DateTime alleenDag(DateTime d) => DateTime(d.year, d.month, d.day);

/// "Vandaag", "Morgen" of "Maandag"; daarna "14 december".
(String, String) dagLabel(DateTime dag, DateTime vandaag) {
  final verschil = alleenDag(dag).difference(alleenDag(vandaag)).inDays;
  final naam = dagNamen[dag.weekday - 1];
  final hoofd = switch (verschil) {
    0 => 'Vandaag',
    1 => 'Morgen',
    _ => '${naam[0].toUpperCase()}${naam.substring(1)}',
  };
  final datum = verschil <= 1
      ? '$naam ${dag.day} ${maandNamen[dag.month - 1]}'
      : '${dag.day} ${maandNamen[dag.month - 1]}';
  return (hoofd, datum);
}

/// "maandag 14 december"
String dagVolledig(DateTime d) => '${dagNamen[d.weekday - 1]} ${d.day} ${maandNamen[d.month - 1]}';
