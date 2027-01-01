import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/online_projection_provider.dart';
import '../player_window/player_window_root.dart';
import '../../theme/dm_tool_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/styled/kit.dart';

/// Player's "Second Screen" tab — renders whatever the DM is currently
/// projecting to online players.
///
/// `onlineProjectionProvider` is fed by `WorldMirrorApplier` from the
/// `world_projection` CDC channel: `null` when the DM is not projecting,
/// a [ProjectionState] otherwise. When projecting, the manifest is rendered
/// by [PlayerWindowRoot] — the exact widget tree used by the local
/// second-window — fed by [onlineProjectionStateProvider].
class PlayerSecondScreenTab extends ConsumerWidget {
  const PlayerSecondScreenTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projection = ref.watch(onlineProjectionProvider);
    if (projection == null) {
      return const _WaitingPlaceholder();
    }
    return PlayerWindowRoot(
      stateProvider: onlineProjectionStateProvider,
      interactive: true,
    );
  }
}

class _WaitingPlaceholder extends StatelessWidget {
  const _WaitingPlaceholder();

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    if (palette.isStyled) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StyledTitle(l10n.playerWaitingForDm, size: 26, maxLines: 3),
              StyledEmpty(icon: Icons.cast, text: l10n.playerWaitingForDmBody),
            ],
          ),
        ),
      );
    }
    return Container(
      color: palette.tabBg,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cast,
                  size: 56, color: palette.sidebarLabelSecondary),
              const SizedBox(height: 12),
              Text(
                L10n.of(context)!.playerWaitingForDm,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: palette.tabActiveText,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                L10n.of(context)!.playerWaitingForDmBody,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  color: palette.sidebarLabelSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
