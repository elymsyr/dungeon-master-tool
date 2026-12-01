import 'package:url_launcher/url_launcher.dart';

/// [href] as a [Uri] if it is safe to hand to the OS, else null.
///
/// Links in card descriptions, downloaded packages and notifications can be
/// written by someone else. Only http, https and mailto pass: any other scheme
/// (`file:`, a network share, a custom protocol handler such as `search-ms:`)
/// would let one click open a local file or program.
Uri? safeExternalLink(String href) {
  final uri = Uri.tryParse(href);
  if (uri == null) return null;
  final safe =
      uri.isScheme('http') || uri.isScheme('https') || uri.isScheme('mailto');
  return safe ? uri : null;
}

/// Opens [href] in the system browser or mail app; does nothing for a link
/// [safeExternalLink] rejects.
Future<void> launchExternalLink(String href) async {
  final uri = safeExternalLink(href);
  if (uri != null) {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
