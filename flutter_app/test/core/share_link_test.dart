import 'package:dungeon_master_tool/core/config/share_link.dart';
import 'package:dungeon_master_tool/core/config/url_scheme_registration.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String? code(String uri) => shareCodeFromUri(Uri.parse(uri));

  test('reads the code from both link forms', () {
    expect(code(shareLinkUrl('0123456789ab')), '0123456789ab');
    expect(code('$appUrlScheme://w/0123456789ab'), '0123456789ab');
    expect(code('$appUrlScheme://w/0123456789ab/'), '0123456789ab');
  });

  test('ignores everything else', () {
    expect(code('$appUrlScheme://auth-callback?code=x'), isNull);
    expect(code('https://dungeon-master-tool.com/privacy'), isNull);
    expect(code('https://evil.test/w/0123456789ab'), isNull);
    expect(
      code('https://dungeon-master-tool.com/w/0123456789ab/cover.png'),
      isNull,
    );
    expect(code('$appUrlScheme://w/../../etc'), isNull);
  });

  test('linux entry quotes the executable', () {
    expect(
      linuxUrlSchemeEntry('/opt/Behind Goblin/app'),
      contains('Exec="/opt/Behind Goblin/app" %u'),
    );
  });
}
