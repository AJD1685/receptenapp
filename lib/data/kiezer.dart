/// "Kies voor mij": een willekeurig recept op basis van een paar keuzes.
library;

import 'dart:math';

import 'models.dart';

enum VleesVisVega { vlees, vis, vega }

/// Woorden waaraan je vlees en vis in de ingrediënten herkent.
const _vleesWoorden = [
  'kip',
  'gehakt',
  'rund',
  'biefstuk',
  'riblap',
  'sukade',
  'varken',
  'spek',
  'ham',
  'bacon',
  'karbonade',
  'worst',
  'chorizo',
  'salami',
  'lam',
  'kalkoen',
  'eend',
  'shoarma',
  'vlees',
  'ossenhaas',
  'entrecote',
  'schnitzel',
  'filet americain',
  'kipfilet',
  'kippendij',
  'pancetta',
  'prosciutto',
  'rookworst',
];
const _visWoorden = [
  'vis',
  'zalm',
  'tonijn',
  'kabeljauw',
  'ansjovis',
  'garnaal',
  'garnalen',
  'gamba',
  'mossel',
  'makreel',
  'forel',
  'pangasius',
  'koolvis',
  'inktvis',
  'kreeft',
  'krab',
  'scampi',
  'haring',
  'sardine',
  'tilapia',
  'heek',
  'schelvis',
  'zeebaars',
  'dorade',
  'schol',
  'tong',
  'octopus',
  'calamari',
  'sint-jakobsschelp',
];

final _woord = RegExp(r'[a-zà-ÿ-]+');

bool _bevat(Recipe r, List<String> woorden) {
  for (final i in r.ingredienten) {
    final naam = i.naam.toLowerCase();
    for (final w in _woord.allMatches(naam)) {
      final woord = w.group(0)!;
      for (final stam in woorden) {
        // Op woordbegin of -eind, zodat 'ham' niet in 'champignon' valt, maar 'kipfilet' wel kip is.
        if (stam.contains(' ') ? naam.contains(stam) : (woord.startsWith(stam) || woord.endsWith(stam))) {
          if (stam == 'tong' && woord != 'tong') continue;
          if (stam == 'lam' && !(woord == 'lam' || woord.startsWith('lams'))) continue;
          if (stam == 'ham' && woord.endsWith('ham') && woord != 'ham') continue;
          return true;
        }
      }
    }
  }
  return false;
}

/// Vlees, vis of vega, aan de hand van de ingrediënten.
VleesVisVega soortVan(Recipe r) => _bevat(r, _vleesWoorden)
    ? VleesVisVega.vlees
    : _bevat(r, _visWoorden)
    ? VleesVisVega.vis
    : VleesVisVega.vega;

enum Afwisseling { maaktNietUit, nietRecent, favorieten }

class Wensen {
  const Wensen({this.categorieId, this.maxMinuten, this.soort, this.afwisseling = Afwisseling.maaktNietUit});

  /// Hoofd- of subcategorie; null = maakt niet uit.
  final String? categorieId;
  final int? maxMinuten;

  /// Vlees, vis of vega; null = maakt niet uit.
  final VleesVisVega? soort;
  final Afwisseling afwisseling;
}

/// De recepten die bij de wensen passen.
/// [recentGepland]: id's die de afgelopen twee weken al gepland stonden.
List<Recipe> passendeRecepten(List<Recipe> recepten, Wensen w, {Set<String> recentGepland = const {}}) => [
  for (final r in recepten)
    if ((w.categorieId == null || r.categorieId == w.categorieId || r.subcategorieId == w.categorieId) &&
        (w.maxMinuten == null || (r.totaleTijd > 0 && r.totaleTijd <= w.maxMinuten!)) &&
        (w.soort == null || soortVan(r) == w.soort) &&
        (w.afwisseling != Afwisseling.favorieten || r.favoriet) &&
        (w.afwisseling != Afwisseling.nietRecent || !recentGepland.contains(r.id)))
      r,
];

/// Kiest er willekeurig één, bij voorkeur een ander dan [vorige].
Recipe? kiesWillekeurig(List<Recipe> kandidaten, {String? vorige, Random? random}) {
  if (kandidaten.isEmpty) return null;
  final keus = kandidaten.length > 1 ? kandidaten.where((r) => r.id != vorige).toList() : kandidaten;
  return keus[(random ?? Random()).nextInt(keus.length)];
}
