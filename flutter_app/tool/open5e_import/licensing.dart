// Open-licence compliance for the Open5e packs, applied by the importer
// ([relicense] runs on every built payload) and by `bin/relicense_packs.dart`
// on the already-built assets.
//
// OGL 1.0a: §7 forbids using Product Identity (book and product names), so OGL
// packs ship under neutral titles; §10 requires a copy of the licence and §6 /
// §15 the copyright notice of every source, so both travel in the pack.

/// Neutral pack titles for OGL sources, keyed by Open5e document slug.
const neutralTitles = <String, String>{
  "a5e-mm": "Advanced Bestiary",
  "ccdx": "Creature Compendium",
  "deepm": "Arcane Spells I",
  "deepmx": "Arcane Spells II",
  "kp": "Arcane Spells III",
  "wz": "Arcane Spells IV",
  "tdcs": "Campaign Options",
  "tob": "Monster Compendium I",
  "tob-2023": "Monster Compendium I (Revised)",
  "tob2": "Monster Compendium II",
  "tob3": "Monster Compendium III",
  "toh": "Hero Options",
  "vom": "Magic Item Compendium",
};

/// OGL §15 line of each OGL source. Must also appear in
/// `assets/licenses/OGL-1.0a.txt` (guarded by `licensing_test.dart`).
const section15 = <String, String>{
  "a5e-mm": "Level Up: Advanced 5th Edition Monstrous Menagerie, Copyright 2021, EN Publishing; Lead Designer Paul Hughes.",
  "ccdx": "Creature Codex, © 2018 Open Design LLC; Authors Wolfgang Baur, Dan Dillon, Richard Green, James Haeck, Chris Harris, Jeremy Hochhalter, James Introcaso, Chris Lockey, Shawn Merwin, and Jon Sawatsky.",
  "deepm": "Deep Magic for 5th Edition, © 2020 Open Design LLC; Authors Dan Dillon, Chris Harris, and Jeff Lee.",
  "deepmx": "Deep Magic for 5th Edition (extended spell releases), Open Design LLC (Kobold Press).",
  "kp": "Kobold Press spell compilation, Open Design LLC (Kobold Press); various authors.",
  "wz": "Warlock (zine), Open Design LLC (Kobold Press); Authors Wolfgang Baur and others.",
  "tdcs": "Critical Role: Tal'Dorei Campaign Setting, Copyright 2017, Green Ronin Publishing, LLC; Authors Matthew Mercer with James Haeck.",
  "tob": "Tome of Beasts, Copyright 2016, Open Design; Authors Chris Harris, Dan Dillon, Rodrigo Garcia Carmona, and Wolfgang Baur.",
  "tob-2023": "Tome of Beasts 1 (2023 Edition), © 2023 Open Design LLC; Authors Dan Dillon, Chris Harris, Rodrigo Garcia Carmona, and Wolfgang Baur.",
  "tob2": "Tome of Beasts 2, © 2020 Open Design LLC; Authors Wolfgang Baur, Celeste Conowitch, Darrin Drader, James Introcaso, Philip Larwood, Jeff Lee, Kelly Pawlik, Brian Suskind, Mike Welham.",
  "tob3": "Tome of Beasts 3, © 2022 Open Design LLC; Authors Wolfgang Baur, Celeste Conowitch, Darrin Drader, James Introcaso, Philip Larwood, Jeff Lee, Kelly Pawlik, Brian Suskind, Mike Welham.",
  "toh": "Tome of Heroes, © 2022 Open Design LLC; Authors Kelly Pawlik, Ben McFarland, and Brian Suskind.",
  "vom": "Vault of Magic, © 2021 Open Design LLC; Authors Phillip Larwood, Jeff Lee, and Christopher Lockey.",
  "open5e": "Open5e Originals, Open5e (https://open5e.com); Authors Ean Moody and others.",
  "open5e-2024": "Open5e Originals, Open5e (https://open5e.com); Authors Ean Moody and others.",
};

/// CC BY 4.0 attribution per source (also offered by the A5E documents).
const ccByAttribution = <String, String>{
  "a5e-ag": "This work includes material taken from the A5E System Reference Document (A5ESRD) by EN Publishing and available at A5ESRD.com, based on Level Up: Advanced 5th Edition, available at www.levelup5e.com. The A5ESRD is licensed under the Creative Commons Attribution 4.0 International License available at https://creativecommons.org/licenses/by/4.0/legalcode. The material was converted into app cards.",
  "a5e-ddg": "This work includes material taken from the A5E System Reference Document (A5ESRD) by EN Publishing and available at A5ESRD.com, based on Level Up: Advanced 5th Edition, available at www.levelup5e.com. The A5ESRD is licensed under the Creative Commons Attribution 4.0 International License available at https://creativecommons.org/licenses/by/4.0/legalcode. The material was converted into app cards.",
  "a5e-gpg": "This work includes material taken from the A5E System Reference Document (A5ESRD) by EN Publishing and available at A5ESRD.com, based on Level Up: Advanced 5th Edition, available at www.levelup5e.com. The A5ESRD is licensed under the Creative Commons Attribution 4.0 International License available at https://creativecommons.org/licenses/by/4.0/legalcode. The material was converted into app cards.",
  "bfrd": "This work includes material taken from the Black Flag Reference Document 1.0 (\"BFRD 1.0\") by Open Design LLC d/b/a Kobold Press and available at https://koboldpress.com/black-flag-reference-document/. The BFRD 1.0 is licensed under the Creative Commons Attribution 4.0 International License available at https://creativecommons.org/licenses/by/4.0/legalcode. The material was converted into app cards.",
  "spells-that-dont-suck": "This work includes material from \"Spells That Don't Suck\" by Ben Somers (somanyrobots) and Omega Ankh, available at https://www.somanyrobots.com/s/Spells-That-Dont-Suck-compressed.pdf, licensed under the Creative Commons Attribution 4.0 International License available at https://creativecommons.org/licenses/by/4.0/legalcode. The material was converted into app cards.",
};

const srd51Notice =
    "System Reference Document 5.1 Copyright 2016, Wizards of the Coast, Inc.; Authors Mike Mearls, Jeremy Crawford, Chris Perkins, Rodney Thompson, Peter Lee, James Wyatt, Robert J. Schwalb, Bruce R. Cordell, Chris Sims, and Steve Townshend, based on original material by E. Gary Gygax and Dave Arneson.";

const oglNotice = "Open Game License v 1.0a Copyright 2000, Wizards of the Coast, Inc.";

/// Setting names that are a publisher's Product Identity and appear inside
/// otherwise open card text. Applied in order.
final _productIdentity = <(Pattern, String)>[
  (RegExp(r'\n*NOTE: Midgard Heroes Handbook has a very different [^\n]*'), ''),
  (RegExp(r'\n*Aridni in Midgard\s*$'), ''),
  (' of Midgard.', '.'),
  (' (see Midgard Heroes Handbook)', ''),
  (' (see Midgard Worldbook)', ''),
  ("If you aren't using the Midgard setting", "If you aren't using shadow corruption"),
];

/// Makes a built pack payload licence-compliant, in place. Idempotent.
/// [oglText] is the contents of `assets/licenses/OGL-1.0a.txt`.
void relicense(Map<String, dynamic> payload, {required String oglText}) {
  final meta = payload['metadata'] as Map<String, dynamic>;
  final slug = meta['source_doc_slug'] as String;
  final oldTitle = meta['title'] as String;
  final cc = ccByAttribution[slug];
  final title = cc == null ? neutralTitles[slug] ?? oldTitle : oldTitle;

  meta['title'] = title;
  if (cc != null) {
    meta['license'] = 'cc-by-40';
    meta['attribution'] = cc;
    meta.remove('license_text');
  } else {
    final line = section15[slug];
    if (line == null) {
      throw StateError('OGL source "$slug" has no §15 copyright notice');
    }
    meta['license'] = 'ogl-10a';
    // §11: no marketing under a contributor's name. The name stays in §15.
    meta['publisher'] = 'Open Game Content';
    meta['attribution'] = 'Open Game Content, used under the Open Game License '
        '1.0a. All game rules text in this package is Open Game Content; '
        'Product Identity of its owners is not included.\n\n'
        'COPYRIGHT NOTICE\n$oglNotice\n$srd51Notice\n$line';
    meta['license_text'] = oglText;
  }

  Object? clean(Object? v) {
    if (v is String) {
      return _productIdentity.fold<String>(
          v, (s, r) => s.replaceAll(r.$1, r.$2));
    }
    if (v is List) return [for (final x in v) clean(x)];
    if (v is Map) {
      return <String, dynamic>{
        for (final e in v.entries) e.key as String: clean(e.value),
      };
    }
    return v;
  }

  final entities = payload['entities'] as Map<String, dynamic>;
  for (final id in entities.keys.toList()) {
    final e = clean(entities[id]) as Map<String, dynamic>;
    for (final holder in [e, e['attributes']]) {
      final source = holder is Map ? holder['source'] : null;
      if (source is String && source.startsWith(oldTitle)) {
        (holder as Map)['source'] = source.replaceFirst(oldTitle, title);
      }
    }
    entities[id] = e;
  }
}
