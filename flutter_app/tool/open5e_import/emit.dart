// Package assembly + asset writer. Produces the `.pkg.json` payload the
// app-side `Open5ePackInstaller` feeds into `PackageRepository.save`.
//
// The payload deliberately ships ONLY `package_name` + `metadata` + `entities`.
// The world_schema / template_id are attached at install time inside the app
// (it embeds the built-in v2 schema), so the asset stays compact and never
// drifts from the live schema definition.
import 'dart:convert';
import 'dart:io';

import 'licensing.dart';
import 'sources.dart';

/// Version stamped into every pack's `metadata.pack_version`.
///
/// `build_catalog` derives the **immutable** `r2_path`
/// (`package/<slug>@<version>.json.gz`) from this, and `publish_catalog` skips
/// an object that already exists — so a rebuild published without bumping this
/// reaches no user. **Bump it on every content release.** Semver-ordered on
/// purpose: the installed-vs-catalog upgrade check (audit D2) is a plain
/// comparison.
///
/// 2.1.0 — class/subclass `features` rows now grant the feature as a real
/// class-feature `feat` card instead of prose only, so a third-party subclass
/// reaches the character sheet at all (745 refs, ~530 new cards). Additive.
/// 2.0.0 — audit phases B1/B2/B3/B4/B8/B9/B11 (2026-08-13), plus L3's
/// `class_refs`/`base_item_ref` and B5's `mechanical_notes` (2026-08-14).
/// Not bumped for B5: 2.0.0 was never uploaded, so no immutable `r2_path`
/// exists for it and folding is safe. Bump on the next release after publish.
const packVersion = '2.1.0';

class PackResult {
  final SourceDoc doc;
  final Map<String, dynamic> payload;
  final Map<String, int> counts;
  const PackResult(this.doc, this.payload, this.counts);
}

PackResult assemblePack({
  required SourceDoc doc,
  required Map<String, dynamic> entities,
  required String sourceDataRev,
}) {
  final counts = <String, int>{};
  for (final e in entities.values) {
    final slug = (e as Map)['type'] as String;
    counts.update(slug, (n) => n + 1, ifAbsent: () => 1);
  }
  final payload = <String, dynamic>{
    'package_name': doc.packageName,
    'metadata': {
      'title': doc.title,
      'publisher': doc.publisher,
      'license': doc.license,
      'attribution': doc.attribution,
      'game_system': doc.gameSystem,
      'source': doc.title,
      'source_doc_slug': doc.slug,
      'pack_version': packVersion,
      'source_data_rev': sourceDataRev,
      'is_srd_overlap': doc.isSrdOverlap,
      'counts': counts,
    },
    'entities': entities,
  };
  if (!doc.isSrdOverlap) {
    relicense(payload,
        oglText: File('assets/licenses/OGL-1.0a.txt').readAsStringSync());
  }
  return PackResult(doc, payload, counts);
}

/// Open5e ships its homebrew "Originals" content as two separate source
/// documents — `open5e` (5e-2014) and `open5e-2024` (5e-2024). We present them
/// as a single "Open5e Originals" package. This folds the `open5e-open5e-2024`
/// result into `open5e-open5e` (recomputing counts), deletes the secondary
/// asset, and returns [results] with the secondary entry removed. No-op if
/// either pack is absent.
List<PackResult> mergeOpen5eOriginals(
    List<PackResult> results, String outDir, String rev) {
  PackResult? primary, secondary;
  for (final r in results) {
    if (r.doc.packageName == 'open5e-open5e') primary = r;
    if (r.doc.packageName == 'open5e-open5e-2024') secondary = r;
  }
  if (primary == null || secondary == null) return results;

  // Audit **R6** (F-open5e-01): the fold takes the secondary document's
  // entities but the pack metadata is the primary's, so a 5e-2024 card used to
  // ship under a `game_system: 5e-2014` label with nothing on the card saying
  // otherwise. Stamp the second document's game system into the entity's
  // `source` when the two documents disagree — the card is what the user reads.
  final secondaryEntities =
      (secondary.payload['entities'] as Map).cast<String, dynamic>();
  if (secondary.doc.gameSystem != primary.doc.gameSystem) {
    for (final row in secondaryEntities.values) {
      if (row is! Map) continue;
      final source = row['source'];
      if (source is String && !source.contains(secondary.doc.gameSystem)) {
        row['source'] = '$source (${secondary.doc.gameSystem})';
      }
    }
  }
  final merged = <String, dynamic>{
    ...(primary.payload['entities'] as Map).cast<String, dynamic>(),
    ...secondaryEntities,
  };
  final remerged = assemblePack(
    doc: primary.doc,
    entities: merged,
    sourceDataRev: rev,
  );
  writePack(remerged, outDir);

  // Drop the now-folded secondary asset so it never ships standalone.
  final stale = File('$outDir/${secondary.doc.packageName}.pkg.json');
  if (stale.existsSync()) stale.deleteSync();

  return [
    for (final r in results)
      if (r.doc.packageName == 'open5e-open5e')
        remerged
      else if (r.doc.packageName != 'open5e-open5e-2024')
        r,
  ];
}

void writePack(PackResult r, String outDir) {
  final dir = Directory(outDir);
  if (!dir.existsSync()) dir.createSync(recursive: true);
  final file = File('$outDir/${r.doc.packageName}.pkg.json');
  // Compact — the payload is machine-read by the installer; minifying keeps the
  // bundled asset small (~40% vs pretty-printed).
  file.writeAsStringSync(jsonEncode(r.payload));
}

void writeUnmappedReport(Map<String, dynamic> report, String outDir) {
  final file = File('$outDir/unmapped_report.json');
  const encoder = JsonEncoder.withIndent('  ');
  file.writeAsStringSync(encoder.convert(report));
}

/// Manifest the app reads (via rootBundle) to discover the bundled packs.
/// Rewrite `manifest.json` for [results], **keeping** the entries this run did
/// not produce.
///
/// `assets/open5e_packs/` can hold packs another pipeline wrote. A plain
/// overwrite silently evicted those entries on every `build_packs` run — the files
/// stayed on disk, so nothing failed; they just stopped being discovered. An
/// entry is carried over only while its `.pkg.json` is still there, so a pack
/// that is genuinely gone still leaves the manifest.
void writeManifest(List<PackResult> results, String outDir) {
  final packs = [
    for (final r in results)
      {
        'asset': '${r.doc.packageName}.pkg.json',
        'package_name': r.doc.packageName,
        'title': (r.payload['metadata'] as Map)['title'],
        'publisher': (r.payload['metadata'] as Map)['publisher'],
        'license': (r.payload['metadata'] as Map)['license'],
        'game_system': r.doc.gameSystem,
        'is_srd_overlap': r.doc.isSrdOverlap,
        'counts': r.counts,
      }
  ];
  final file = File('$outDir/manifest.json');
  final mine = {for (final p in packs) p['asset'] as String};
  final foreign = <Map<String, dynamic>>[];
  if (file.existsSync()) {
    final prev = jsonDecode(file.readAsStringSync());
    if (prev is Map && prev['packs'] is List) {
      for (final p in prev['packs'] as List) {
        if (p is! Map) continue;
        final asset = p['asset'];
        if (asset is! String || mine.contains(asset)) continue;
        if (File('$outDir/$asset').existsSync()) {
          foreign.add(Map<String, dynamic>.from(p));
        }
      }
    }
  }
  const encoder = JsonEncoder.withIndent('  ');
  file.writeAsStringSync(
      '${encoder.convert({'packs': [...foreign, ...packs]})}\n');
}
