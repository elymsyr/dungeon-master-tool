// The world building starter: eight empty categories plus the player card,
// in every app language, with no dangling card link.
//
//   cd flutter_app && flutter test test/presentation/world_building_template_test.dart

import 'dart:convert';

import 'package:dungeon_master_tool/domain/entities/schema/field_schema.dart';
import 'package:dungeon_master_tool/domain/entities/schema/world_schema.dart';
import 'package:dungeon_master_tool/domain/services/free_template.dart';
import 'package:dungeon_master_tool/domain/services/template_edit.dart';
import 'package:dungeon_master_tool/presentation/l10n/app_localizations.dart';
import 'package:dungeon_master_tool/presentation/screens/hub/world_building_template.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final locale in L10n.supportedLocales) {
    test('${locale.languageCode}: a complete free template', () {
      final l10n = lookupL10n(locale);
      final t = worldBuildingTemplate(l10n,
          id: 'w1', name: 'W', now: '2026-12-31T00:00:00.000Z');

      expect(isFreeTemplate(t), isTrue);
      expect(t.categories.map((c) => c.slug), [
        'location',
        'character',
        'community',
        'people',
        'belief',
        'event',
        'artifact',
        'note',
        'player-character',
      ]);
      expect(t.categories.where((c) => c.isPlayerCard == true), hasLength(1));
      expect(missingOwnFields(t), isEmpty);

      final slugs = {for (final c in t.categories) c.slug};
      for (final c in t.categories) {
        expect(c.fields.length, lessThanOrEqualTo(5), reason: c.slug);
        expect(c.fields.map((f) => f.fieldKey).toSet(), hasLength(c.fields.length));
        for (final f in c.fields) {
          expect(slugs, containsAll(f.validation.allowedTypes ?? const []),
              reason: '${c.slug}.${f.fieldKey}');
          if (f.fieldType == FieldType.enum_) {
            expect(f.validation.allowedValues, isNotEmpty);
          }
        }
      }

      // Stored as JSON in `user_templates`.
      expect(
        WorldSchema.fromJson(
            jsonDecode(jsonEncode(t.toJson())) as Map<String, dynamic>),
        t,
      );
    });
  }
}
