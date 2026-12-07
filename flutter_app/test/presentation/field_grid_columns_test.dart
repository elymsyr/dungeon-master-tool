// A field grid drops a column when a cell gets too narrow for a labelled
// field (its 140 px label plus room for the value); before, the value's input
// shrank to nothing — the free sheet's 5-column Currency at 704 px gave
// 134.4 px cells (RAPOR-2 #8).
//
//   cd flutter_app && flutter test test/presentation/field_grid_columns_test.dart

import 'package:dungeon_master_tool/presentation/screens/database/entity_card.dart';
import 'package:dungeon_master_tool/presentation/widgets/field_widgets/field_widget_factory.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a grid keeps its columns while every cell holds a labelled field', () {
    const cell = FieldWidgetFactory.minFieldWidth;
    expect(fitGridColumns(5, 5 * cell + 4 * 8), 5);
    expect(fitGridColumns(5, 5 * cell + 4 * 8 - 1), 4);
    expect(fitGridColumns(5, 704), 3);
    expect(fitGridColumns(2, 100), 1);
    expect(fitGridColumns(3, double.infinity), 3);
  });
}
