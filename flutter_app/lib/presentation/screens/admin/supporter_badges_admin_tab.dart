import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/supporter_badges_provider.dart';
import '../../../data/datasources/remote/supporter_badges_remote_ds.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/supporter_badge.dart';

/// Admin tab: find a user by username and give / change / remove their
/// Patreon supporter badge. Empty search lists the current holders.
class SupporterBadgesAdminTab extends ConsumerStatefulWidget {
  const SupporterBadgesAdminTab({super.key});

  @override
  ConsumerState<SupporterBadgesAdminTab> createState() =>
      _SupporterBadgesAdminTabState();
}

class _SupporterBadgesAdminTabState
    extends ConsumerState<SupporterBadgesAdminTab> {
  final _controller = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _search() => setState(() => _query = _controller.text.trim());

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    final async = _query.isEmpty
        ? ref.watch(supporterBadgeHoldersProvider)
        : ref.watch(supporterBadgeSearchProvider(_query));

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              hintText: l10n.badgeSearchHint,
              prefixIcon: const Icon(Icons.search, size: 18),
              isDense: true,
              border: const OutlineInputBorder(),
              suffixIcon: _query.isEmpty
                  ? IconButton(
                      icon: const Icon(Icons.arrow_forward, size: 18),
                      onPressed: _search,
                    )
                  : IconButton(
                      icon: const Icon(Icons.clear, size: 18),
                      onPressed: () {
                        _controller.clear();
                        _search();
                      },
                    ),
            ),
          ),
          const SizedBox(height: 12),
          if (_query.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                l10n.badgeHolders,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: palette.sidebarLabelSecondary,
                ),
              ),
            ),
          Expanded(
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(
                child: Text(
                  l10n.hubErrorGeneric('$e'),
                  style: TextStyle(color: palette.dangerBtnBg),
                ),
              ),
              data: (rows) => rows.isEmpty
                  ? Center(
                      child: Text(
                        _query.isEmpty
                            ? l10n.badgeHoldersEmpty
                            : l10n.discoverEmptySearch,
                        style: TextStyle(color: palette.sidebarLabelSecondary),
                      ),
                    )
                  : ListView.separated(
                      itemCount: rows.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _BadgeRow(row: rows[i]),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeRow extends ConsumerWidget {
  final SupporterBadgeRow row;
  const _BadgeRow({required this.row});

  Future<void> _set(
    BuildContext context,
    WidgetRef ref,
    SupporterTier? tier,
  ) async {
    final l10n = L10n.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (row.fromPatreon) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(l10n.badgePatreonChangeWarning),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.btnCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.btnContinue),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await ref
          .read(supporterBadgesDataSourceProvider)
          .setBadge(row.userId, tier);
      ref.invalidate(supporterBadgeHoldersProvider);
      ref.invalidate(supporterBadgeSearchProvider);
      ref.invalidate(supporterTiersProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.badgeUpdated(row.username, supporterTierLabel(l10n, tier)),
          ),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.hubErrorGeneric('$e'))),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    final tier = row.tier;
    final accent = tier == null
        ? palette.featureCardAccent
        : supporterTierColor(tier);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        border: Border.all(
          color: tier == null ? palette.featureCardBorder : accent,
        ),
        borderRadius: palette.cbr,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: accent.withValues(alpha: 0.15),
            foregroundImage: row.avatarUrl == null
                ? null
                : NetworkImage(row.avatarUrl!),
            child: tier == null
                ? Icon(Icons.person_outline, size: 18, color: accent)
                : Image.asset(supporterTierAsset(tier), height: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '@${row.username}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: palette.tabActiveText,
                  ),
                ),
                if (row.displayName?.isNotEmpty ?? false)
                  Text(
                    row.displayName!,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.sidebarLabelSecondary,
                    ),
                  ),
                if (row.fromPatreon)
                  Text(
                    l10n.badgeSourcePatreon,
                    style: TextStyle(fontSize: 11, color: accent),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          DropdownButton<SupporterTier?>(
            value: tier,
            isDense: true,
            underline: const SizedBox.shrink(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: palette.tabActiveText,
            ),
            items: [
              for (final t in [null, ...SupporterTier.values])
                DropdownMenuItem(
                  value: t,
                  child: Text(
                    supporterTierLabel(l10n, t),
                    style: t == null
                        ? null
                        : TextStyle(color: supporterTierColor(t)),
                  ),
                ),
            ],
            onChanged: (t) {
              if (t != tier) _set(context, ref, t);
            },
          ),
        ],
      ),
    );
  }
}
