// RAPOR-4 #1'in paket eşi: DM'in paylaştığı paket oyuncunun aynı adlı kendi
// paketinin üstüne yazılmaz, boş bir adla iner.
import 'package:dungeon_master_tool/application/services/srd_core_package_bootstrap.dart';
import 'package:dungeon_master_tool/application/services/world_mirror_applier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<String> pick(String name, Set<String> local) =>
      freeSharedPackageName(name, (n) async => local.contains(n));

  test('ad boşsa aynen', () async {
    expect(await pick('Homebrew', {'Other'}), 'Homebrew');
  });

  test('ad oyuncunun kendi paketindeyse ayrı ad', () async {
    expect(await pick('Homebrew', {'Homebrew'}), 'Homebrew (2)');
    expect(await pick('Homebrew', {'Homebrew', 'Homebrew (2)'}),
        'Homebrew (3)');
  });

  test('yerleşik paket adı değişmez', () async {
    expect(await pick(srdCorePackageName, {srdCorePackageName}),
        srdCorePackageName);
  });
}
