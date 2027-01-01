import 'package:flutter/material.dart';

import '../../theme/dm_tool_colors.dart';
import 'kit.dart';

/// Heads a group of settings. Classic keeps its list tile; the Rulebook and
/// the Gallery use their own section heading with the explanation under it.
class FormHead extends StatelessWidget {
  const FormHead(this.title, {super.key, this.body});
  final String title;
  final String? body;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    if (!p.isStyled) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: body == null ? null : Text(body!),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StyledSection(title),
          if (body != null) StyledCaption(body!, maxLines: 8, size: 15),
        ],
      ),
    );
  }
}
