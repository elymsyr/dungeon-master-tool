import 'dart:io';

import 'package:flutter/foundation.dart';

import 'share_link.dart';

/// Windows ve Linux'ta `appUrlScheme://` linklerini bu kuruluma bağlar —
/// ikisinin de kurulum sihirbazı yok (zip dağıtılıyor), o yüzden açılışta
/// kullanıcı kapsamında yazılır. Android, iOS, macOS manifestten okur.
/// Best-effort: başarısız olursa yalnız "uygulamada aç" düğmesi çalışmaz.
Future<void> registerUrlScheme() async {
  if (kIsWeb) return;
  try {
    final exe = Platform.resolvedExecutable;
    if (Platform.isWindows) {
      const key =
          r'HKCU\Software\Classes\'
          '$appUrlScheme';
      await Process.run('reg', [
        'add',
        key,
        '/v',
        'URL Protocol',
        '/d',
        '',
        '/f',
      ]);
      await Process.run('reg', [
        'add',
        '$key\\shell\\open\\command',
        '/ve',
        '/d',
        '"$exe" "%1"',
        '/f',
      ]);
    } else if (Platform.isLinux) {
      final home = Platform.environment['HOME'];
      if (home == null) return;
      final data =
          Platform.environment['XDG_DATA_HOME'] ?? '$home/.local/share';
      const name = '$appUrlScheme.url.desktop';
      final file = File('$data/applications/$name');
      final entry = linuxUrlSchemeEntry(exe);
      if (await file.exists() && await file.readAsString() == entry) return;
      await file.parent.create(recursive: true);
      await file.writeAsString(entry);
      await Process.run('xdg-mime', [
        'default',
        name,
        'x-scheme-handler/$appUrlScheme',
      ]);
    }
  } catch (e) {
    debugPrint('url scheme registration failed: $e');
  }
}

@visibleForTesting
String linuxUrlSchemeEntry(String executable) =>
    '[Desktop Entry]\n'
    'Type=Application\n'
    'Name=Behind Goblin\n'
    'Exec="$executable" %u\n'
    'NoDisplay=true\n'
    'Terminal=false\n'
    'MimeType=x-scheme-handler/$appUrlScheme;\n';
