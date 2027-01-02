// What makes an update an update: the OS ids and the data folder. Changing any
// of these installs a second app or opens an empty one. The visible name
// ("Behind Goblin") may change; these may not. See README.md.
//
//   cd flutter_app && flutter test test/upgrade/app_identity_test.dart

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  const identity = <String, List<String>>{
    'android/app/build.gradle.kts': [
      'applicationId = "com.elymsyr.dungeon_master_tool"',
    ],
    'ios/Runner.xcodeproj/project.pbxproj': [
      'PRODUCT_BUNDLE_IDENTIFIER = com.elymsyr.dungeonMasterTool;',
    ],
    'macos/Runner/Configs/AppInfo.xcconfig': [
      'PRODUCT_BUNDLE_IDENTIFIER = com.elymsyr.dungeonMasterTool',
    ],
    'linux/CMakeLists.txt': [
      'set(APPLICATION_ID "com.elymsyr.dungeon_master_tool")',
    ],
    // path_provider builds %APPDATA%\<CompanyName>\<ProductName> from these.
    'windows/runner/Runner.rc': [
      'VALUE "CompanyName", "com.elymsyr"',
      'VALUE "ProductName", "Dungeon Master Tool"',
    ],
    'lib/core/config/app_paths.dart': [
      "_appDirName = 'DungeonMasterTool'",
    ],
  };

  for (final MapEntry(key: path, value: lines) in identity.entries) {
    test(path, () {
      final text = File(path).readAsStringSync();
      for (final line in lines) {
        expect(text, contains(line));
      }
    });
  }
}
