import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/supporter_badges_provider.dart';
import '../../../data/datasources/remote/supporter_badges_remote_ds.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/supporter_badge.dart';
import '../../widgets/styled/reading_text.dart';

/// Admin tab: find a user by username, see each badge they hold and where it
/// came from (manual / Patreon / GitHub), give or remove badges one by one.
/// Empty search lists the current holders.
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

String _sourceLabel(L10n l10n, BadgeSource s) => switch (s) {
  BadgeSource.manual => l10n.badgeSourceManual,
  BadgeSource.patreon => l10n.badgeSourcePatreon,
  BadgeSource.github => l10n.badgeSourceGithub,
  BadgeSource.newsletter => l10n.badgeSourceNewsletter,
};

class _BadgeRow extends ConsumerWidget {
  final SupporterBadgeRow row;
  const _BadgeRow({required this.row});

  Future<void> _set(
    BuildContext context,
    WidgetRef ref,
    SupporterTier tier, {
    required bool grant,
    BadgeSource? source,
  }) async {
    final l10n = L10n.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (!grant && source != null && source != BadgeSource.manual) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => ReadingText(child: AlertDialog(
          content: Text(l10n.badgeAutoRemoveWarning(_sourceLabel(l10n, source))),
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
        )),
      );
      if (ok != true) return;
    }
    try {
      await ref
          .read(supporterBadgesDataSourceProvider)
          .setBadge(row.userId, tier, grant: grant);
      ref.invalidate(supporterBadgeHoldersProvider);
      ref.invalidate(supporterBadgeSearchProvider);
      ref.invalidate(supporterTiersProvider);
      final label = supporterTierLabel(l10n, tier);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            grant
                ? l10n.badgeUpdated(row.username, label)
                : l10n.badgeRemoved(row.username, label),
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
    final first = row.badges.firstOrNull?.tier;
    final accent = first == null
        ? palette.featureCardAccent
        : supporterTierColor(first);
    final missing = [
      for (final t in SupporterTier.values)
        if (!row.badges.any((b) => b.tier == t)) t,
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        border: Border.all(
          color: first == null ? palette.featureCardBorder : accent,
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
            child: Icon(Icons.person_outline, size: 18, color: accent),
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
                if (row.badges.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final b in row.badges)
                        InputChip(
                          visualDensity: VisualDensity.compact,
                          avatar: Image.asset(
                            supporterTierAsset(b.tier),
                            height: 16,
                          ),
                          label: Text(
                            '${supporterTierLabel(l10n, b.tier)} · '
                            '${_sourceLabel(l10n, b.source)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: supporterTierColor(b.tier),
                            ),
                          ),
                          side: BorderSide(color: supporterTierColor(b.tier)),
                          onDeleted: () => _set(
                            context,
                            ref,
                            b.tier,
                            grant: false,
                            source: b.source,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (missing.isNotEmpty)
            PopupMenuButton<SupporterTier>(
              tooltip: l10n.badgeAdd,
              icon: const Icon(Icons.add_circle_outline, size: 20),
              onSelected: (t) => _set(context, ref, t, grant: true),
              itemBuilder: (_) => [
                for (final t in missing)
                  PopupMenuItem(
                    value: t,
                    child: Row(
                      children: [
                        Image.asset(supporterTierAsset(t), height: 18),
                        const SizedBox(width: 8),
                        Text(
                          supporterTierLabel(l10n, t),
                          style: TextStyle(color: supporterTierColor(t)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
