// Uzun formlar tek karede değil, parça parça kurulmalı.
//
//   cd flutter_app && flutter test test/presentation/widgets/spread_column_test.dart

import 'package:dungeon_master_tool/presentation/widgets/perf/spread_column.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget page(Object id, {int count = 40, List<Widget>? extra}) => MaterialApp(
    home: SingleChildScrollView(
      child: SpreadColumn(
        page: id,
        first: 4,
        children: [
          ...?extra,
          for (var i = 0; i < count; i++)
            SizedBox(height: 50, child: Text('$id-$i')),
        ],
      ),
    ),
  );

  testWidgets('ilk kare yalnız ilk ekranı kurar, kalanı arkadan gelir', (
    t,
  ) async {
    await t.pumpWidget(page('a'));
    expect(find.byType(Text), findsNWidgets(4));
    var before = 4;
    while (before < 40) {
      await t.pump();
      final now = find.byType(Text).evaluate().length;
      expect(now, greaterThan(before));
      expect(now - before, lessThanOrEqualTo(8));
      before = now;
    }
    await t.pumpAndSettle();
    expect(find.byType(Text), findsNWidgets(40));
  });

  testWidgets('başka sayfa baştan başlar, aynı sayfa kurulu kalır', (t) async {
    await t.pumpWidget(page('a'));
    await t.pumpAndSettle();
    await t.pumpWidget(page('a', count: 39));
    expect(find.byType(Text), findsNWidgets(39));
    await t.pumpWidget(page('b'));
    expect(find.byType(Text), findsNWidgets(4));
    await t.pumpAndSettle();
    expect(find.text('b-39'), findsOneWidget);
  });

  testWidgets('iç içe sütunların ikisi de tamamlanır', (t) async {
    await t.pumpWidget(
      page(
        'a',
        extra: [
          SpreadColumn(
            first: 1,
            children: [for (var i = 0; i < 12; i++) Text('in-$i')],
          ),
        ],
      ),
    );
    expect(find.text('in-11'), findsNothing);
    await t.pumpAndSettle();
    expect(find.text('in-11'), findsOneWidget);
    expect(find.text('a-39'), findsOneWidget);
  });
}
