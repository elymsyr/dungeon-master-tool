// Sorts a template's fields for reading: short ones become facts on a line,
// long text and linked cards get a heading, the rest draws itself. Shared by
// the entity card and the character sheet.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/services/content_translator.dart';
import '../../../domain/entities/entity.dart';
import '../../../domain/entities/schema/field_schema.dart';
import '../dice/dice_fab.dart';
import '../field_widgets/field_widget_factory.dart';
import 'card_page.dart';

/// Whether [v] holds anything worth showing outside edit mode.
bool isFieldFilled(FieldSchema f, dynamic v) {
  if (v == null) return false;
  if (v is bool) return v;
  if (v is num) return true;
  if (v is String) return v.isNotEmpty;
  if (v is List) return v.isNotEmpty;
  if (v is Map) {
    if (v.isEmpty) return false;
    if (v.containsKey('count')) {
      final c = v['count'];
      return c is num && c > 0;
    }
    if (v.containsKey('rows')) {
      final r = v['rows'];
      return r is List && r.isNotEmpty;
    }
    return v.values.any((vv) {
      if (vv == null) return false;
      if (vv is String) return vv.isNotEmpty;
      if (vv is List) return vv.isNotEmpty;
      if (vv is Map) return vv.isNotEmpty;
      if (vv is bool) return vv;
      return true;
    });
  }
  return true;
}

/// Ids of the cards [v] points at, leaving out the ones that are not there.
List<String> linkedIds(dynamic v, Map<String, Entity> entities) => [
  if (v is List)
    for (final e in v)
      e is Map && e['id'] is String
          ? e['id'] as String
          : resolveRelationId(e, entities),
].where(entities.containsKey).toList();

/// Parts worth a heading: long text and linked cards that bring their text.
bool isReadingField(FieldSchema f, dynamic v, Map<String, Entity> entities) {
  if (f.fieldType == FieldType.markdown || f.fieldType == FieldType.textarea) {
    return true;
  }
  return f.isList &&
      f.fieldType == FieldType.relation &&
      !f.hasEquip &&
      linkedIds(v, entities).isNotEmpty;
}

/// [f] as a short fact, or null when it has to draw itself.
CardFact? fieldFact(
  BuildContext context,
  WidgetRef ref,
  FieldSchema f,
  dynamic raw, {
  required String slug,
  required ContentTranslator tx,
  required Map<String, Entity> entities,
  required bool free,
  required CardValue Function(String id) link,
}) {
  final value = tx.value(slug, f, raw);
  final label = tx.field(f).label;
  if (f.isList) {
    if (f.fieldType == FieldType.relation && !f.hasEquip) {
      final ids = linkedIds(raw, entities);
      // Linked cards with text of their own are read, not listed. Classes
      // and the like carry a whole chapter: their name is enough.
      if (ids.isEmpty ||
          ids.any(
            (id) =>
                entities[id]!.description.isNotEmpty &&
                (free ||
                    !noInlineDescCats.contains(entities[id]!.categorySlug)),
          )) {
        return null;
      }
      return CardFact(label, [for (final id in ids.toSet()) link(id)]);
    }
    if (f.fieldType == FieldType.enum_ && value is List) {
      return CardFact(label, [for (final v in value) CardValue('$v')]);
    }
    return null;
  }
  switch (f.fieldType) {
    case FieldType.integer:
    case FieldType.float_:
    case FieldType.characterLevel:
      return CardFact(label, [CardValue('$value')], numeric: true);
    case FieldType.text:
    case FieldType.enum_:
    case FieldType.date:
      final t = '$value';
      if (t.length > 80) return null;
      return CardFact(label, [
        CardValue(t),
      ], numeric: num.tryParse(t) != null);
    case FieldType.dice:
      final t = '$value';
      return CardFact(label, [
        CardValue(
          t,
          onTap: parseDiceNotation(t) == null
              ? null
              : () => rollDiceNotation(context, ref, t, label: label),
        ),
      ]);
    case FieldType.boolean_:
      // In a free world the box stays live outside edit mode.
      return free ? null : CardFact(label, const []);
    case FieldType.tagList:
      if (value is! List) return null;
      return CardFact(label, [for (final v in value) CardValue('$v')]);
    case FieldType.relation:
      final id = resolveRelationId(raw, entities);
      return entities.containsKey(id) ? CardFact(label, [link(id)]) : null;
    case FieldType.rangedSenseList:
      if (value is! List || value.isEmpty) return null;
      final out = <CardValue>[];
      for (final row in value) {
        if (row is! Map) return null;
        final id = resolveRelationId(row['sense_ref'], entities);
        if (!entities.containsKey(id)) return null;
        final sense = link(id);
        out.add(
          CardValue(
            row['range_ft'] == null
                ? sense.text
                : '${sense.text} ${row['range_ft']} ft',
            onTap: sense.onTap,
            onLongPress: sense.onLongPress,
          ),
        );
      }
      return CardFact(label, out);
    default:
      return null;
  }
}
