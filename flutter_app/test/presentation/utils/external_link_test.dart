import 'package:dungeon_master_tool/presentation/utils/external_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('only http, https and mailto links are opened', () {
    for (final href in [
      'https://example.com/a?b=1',
      'http://example.com',
      'HTTPS://example.com',
      'mailto:dm@example.com',
    ]) {
      expect(safeExternalLink(href), isNotNull, reason: href);
    }
    for (final href in [
      'file:///C:/Windows/System32/calc.exe',
      'file://server/share/x.exe',
      r'\\server\share\x.exe',
      'C:/Windows/System32/calc.exe',
      r'search-ms:query=x&crumb=location:\\server\share',
      'ms-settings:',
      'javascript:alert(1)',
      'smb://server/share',
      '//example.com/x',
      'relative/path',
      '',
    ]) {
      expect(safeExternalLink(href), isNull, reason: href);
    }
  });
}
