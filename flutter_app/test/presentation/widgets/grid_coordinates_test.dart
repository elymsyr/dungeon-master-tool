import 'package:dungeon_master_tool/domain/entities/projection/battle_map_snapshot.dart';
import 'package:dungeon_master_tool/presentation/widgets/battle_map/grid_coordinates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('columns are lettered A…Z, then AA, AB', () {
    expect([0, 25, 26, 27, 51, 52, 701, 702].map(columnLabel),
        ['A', 'Z', 'AA', 'AB', 'AZ', 'BA', 'ZZ', 'AAA']);
  });

  test('the toggle reaches the player snapshot, off by default', () {
    expect(const BattleMapSnapshot().gridCoordinates, isFalse);
    final sent = const BattleMapSnapshot(gridCoordinates: true).toJson();
    expect(BattleMapSnapshot.fromJson(sent).gridCoordinates, isTrue);
  });
}
