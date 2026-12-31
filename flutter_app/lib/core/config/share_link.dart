/// Paylaşım linki: `https://dungeon-master-tool.com/w/<code>` ve sayfadaki
/// "uygulamada aç" düğmesinin kullandığı `com.elymsyr.dungeonmastertool://w/<code>`.
/// Web tarafı: `cloudflare/share`.
const shareLinkHost = 'dungeon-master-tool.com';
const appUrlScheme = 'com.elymsyr.dungeonmastertool';

final _code = RegExp(r'^[0-9a-f]{12}$');

String shareLinkUrl(String code) => 'https://$shareLinkHost/w/$code';

/// [uri] bir paylaşım linkiyse kodu, değilse (ör. OAuth dönüşü) null.
String? shareCodeFromUri(Uri uri) {
  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  final String? code;
  if (uri.scheme == appUrlScheme && uri.host == 'w') {
    code = segments.length == 1 ? segments.single : null;
  } else if (uri.scheme == 'https' && uri.host == shareLinkHost) {
    code = segments.length == 2 && segments.first == 'w' ? segments.last : null;
  } else {
    code = null;
  }
  return code != null && _code.hasMatch(code) ? code : null;
}
