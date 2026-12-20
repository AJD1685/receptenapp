part of 'engels.dart';

/// Keukentaal waar een vertaler over struikelt, omgezet in simpeler Engels. Zonder dit
/// wordt "cook on HIGH for 4 hours or LOW for 6" bijvoorbeeld "laag op hoog, 6 uur".
/// De volgorde telt: eerste regels maken het werk voor latere regels makkelijker.
final _eenvoudiger = <(RegExp, String)>[
  for (final (patroon, tekst) in const [
    (r'\b(slow ?cooker|crock ?-?pot) \((slow ?cooker|crock ?-?pot)\)', 'slowcooker'),
    (r'\b(slow ?cooker|crock ?-?pot)\b', 'slowcooker'),
    (r'\s*\((corn ?starch|corn ?flour)[^)]*\)', ''),
    (r'\bcorn ?flour\b', 'cornstarch'),
    (r'\b(switched |turned )?onto (high|low)\b', r'on $2'),
    (r'\b(put|place) the lid on and\b', r'$1 the lid on.'),
    (r'\bcover and cook on (high|low)\b', r'put the lid on. Cook on $1'),
    (r'\bcook (on )?(high|low) for ([^.]+?),? or (on )?(high|low) for\b', r'cook on $2 for $3 or on $5 for'),
    (r'\bapart from\b', 'except'),
    (r'\bexcept the (\w+),', r'except the $1'),
    (r'\bmix into the cornstarch\b', 'mix with the cornstarch'),
    (r'\bgive (it|everything) a (good|quick) (stir|mix)\b', 'stir well'),
    (r'\btender\b', 'soft'),
    (r'\bshred the (\w+)', r'pull the $1 apart'),
    (r'\bwhisk until (totally |completely )?smooth\b', 'stir until smooth'),
    (r'\bwhisk together\b', 'mix'),
    (r'\badd back in(to)? the\b', 'put it back in the'),
    (r'\byou may find that\b\s*', ''),
    (r"\bif it (doesn't|doesn’t|does not|hasn't|hasn’t),? (just )?", 'if not, '),
    (r'\bleave in the\b', 'leave it in the'),
    (r'(,| and)? stirring (occasionally|regularly|often|frequently|constantly)\b', r' and stir $2'),
    (r'\bserve sprinkled with ([^.]+)', r'sprinkle with $1 and serve'),
    (r'\bparchment paper\b', 'baking paper'),
    (r'\bbaking (sheet|pan)\b', 'baking tray'),
    (r'\bline (a|the) ([\w ]+?) with\b', r'cover $1 $2 with'),
    (r'\bseason (to taste )?with salt and (black )?pepper\b( to taste)?', r'add salt and $2pepper'),
    (r'\bseason with\b', 'sprinkle with'),
    (r'\bpour in\b', 'add'),
    (r'\bfold in\b', 'stir in'),
    (r'\bbring to a (gentle )?simmer\b', 'let it simmer gently'),
    (r'\b(reduce|lower|turn down) the heat( to (medium-?)?low)?,? and (let it )?simmer\b', 'let it simmer on low heat'),
    (r'\btoss the\b', 'mix the'),
    (r'\btop with\b', 'sprinkle with'),
    (r'\bbroil\b', 'grill in the oven'),
    (r'\buntil fragrant\b', 'until it smells good'),
    (r'\bskillet\b', 'frying pan'),
    (r'\bsaut[eé]\b', 'fry'),
    (r'\b(toothpick|skewer) inserted (in|into) the (cent(er|re)|middle)( of the cake)? comes\b', r'$1 comes'),
  ])
    (RegExp(patroon, caseSensitive: false), tekst),
];

/// Woorden die de vertaler te letterlijk neemt, rechtgezet in het Nederlands.
final _rechtgezet = <(RegExp, String)>[
  for (final (patroon, tekst) in const [
    (
      r'\b(langzame koker|langzaam ?koker|trage koker|langzame fornuis|slow-fornuis|traag-?(schokker|koker|fornuis)|slow ?cooker|crock ?pot)\b',
      'slowcooker',
    ),
    (r'\b(ma[iï]smeel|ma[iï]szetmeel|ma[iï]zena|ma[iï]sflour|cornflour|cornstarch)\b', 'maïzena'),
    (r'\b(lente-?uitjes|lente-?uien)\b', 'bosuitjes'),
    (r'\bvan de slowcooker$', 'uit de slowcooker'),
    (r'(?<!be)\bstrooi met\b', 'bestrooi met'),
    (r'\ben dienen\b', 'en serveer'),
    (r'\bgedraineerde\b', 'uitgelekte'),
    (r'\bde crème\b', 'de room'),
    (r'\bhet maïzena\b', 'de maïzena'),
    (r'\bdraadrek\b', 'rooster'),
    (r'\btot het goudbruin(?! is)\b', 'tot het goudbruin is'),
    (r'\bop (lage|laag) (hitte|warmte)\b', 'op laag vuur'),
    (r'\bop (hoge|hoog) (hitte|warmte)\b', 'op hoog vuur'),
    (r'(\d)\s*°\s*C\b', r'$1 °C'),
  ])
    (RegExp(patroon, caseSensitive: false), tekst),
];

/// Smaakmakers die in Engelse titels los voor het gerecht staan: "Honey Garlic Chicken".
final _titelSmaken = RegExp(
  r'^(honey|garlic|lemon|lime|butter|chil[li]+|ginger|soy|mustard|parmesan|herb|maple) '
  r'(honey|garlic|lemon|lime|butter|chil[li]+|ginger|soy|mustard|parmesan|herb|maple) (\w+)\b',
);

String _vervang(String zin, List<(RegExp, String)> regels) {
  var t = zin;
  for (final (patroon, tekst) in regels) {
    t = t.replaceAllMapped(patroon, (m) {
      final nieuw = tekst.replaceAllMapped(RegExp(r'\$(\d)'), (g) => m[int.parse(g[1]!)] ?? '');
      final begin = m[0]!.trimLeft();
      if (nieuw == 'slowcooker') return nieuw;
      // Een hoofdletter aan het begin van de zin blijft een hoofdletter.
      return begin.isNotEmpty && begin[0] != begin[0].toLowerCase() ? _hoofdletter(nieuw) : nieuw;
    });
  }
  // Een regel kan een zin in tweeën knippen: de tweede begint dan ook met een hoofdletter.
  t = t.replaceAllMapped(RegExp(r'(\. )([a-z])'), (m) => '${m[1]}${m[2]!.toUpperCase()}');
  return _hoofdletter(_enkeleSpaties(t));
}

/// "Slow Cooker Honey Garlic Chicken" → "chicken with honey and garlic from the slowcooker".
String _titelVoorbereid(String titel) {
  var t = _enkeleSpaties(titel.replaceAll(RegExp(r'[{}()]'), '')).toLowerCase();
  final pan = RegExp(r'^(easy |the best |best )?(slow ?cooker|crock ?-?pot) ').firstMatch(t);
  if (pan != null) t = t.substring(pan.end);
  t = t.replaceFirstMapped(_titelSmaken, (m) => '${m[3]} with ${m[1]} and ${m[2]}');
  // Geen twee keer "with" achter elkaar.
  if (' with '.allMatches(t).length == 2) t = t.replaceFirst(' with ', ', with ', t.indexOf(' with ') + 1);
  return _hoofdletter(pan == null ? t : '$t from the slowcooker');
}
