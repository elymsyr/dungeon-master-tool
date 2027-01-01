import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/social_providers.dart';
import '../../../core/utils/cached_provider.dart';
import '../../../core/utils/error_format.dart';
import '../../../core/utils/screen_type.dart';
import '../../../core/utils/world_languages.dart';
import '../../dialogs/apply_listing_dialog.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/connection_error_view.dart';
import '../../widgets/listing_banner_card.dart';
import '../../widgets/styled/kit.dart';
import '../../widgets/styled/option_row.dart';
import '../../widgets/styled/shelf.dart';
import 'social_shell.dart';

class GameListingsTab extends ConsumerWidget {
  const GameListingsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Theme.of(context).extension<DmToolColors>()!;
    final hPad = p.isStyled
        ? 20.0
        : isPhone(context)
        ? 12.0
        : 24.0;
    return RefreshIndicator(
      onRefresh: () async {
        invalidateCachePrefix('gameListings:');
        ref.invalidate(openGameListingsProvider);
      },
      child: ListView(
        padding: EdgeInsets.fromLTRB(hPad, p.isStyled ? 14 : 20, hPad,
            24 + (p.isStyled ? MediaQuery.paddingOf(context).bottom : 0)),
        children: [
          if (p.isStyled) const _FilterLine() else const _GameListingFilterBar(),
          SizedBox(height: p.isStyled ? 8 : 16),
          const _FeedGameListings(),
        ],
      ),
    );
  }
}

/// The filters in force, and the sheet that changes them.
class _FilterLine extends ConsumerWidget {
  const _FilterLine();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final f = ref.watch(gameListingFiltersProvider);
    void set(GameListingFilters v) =>
        ref.read(gameListingFiltersProvider.notifier).state = v;
    final active = [
      if (f.gameLanguage != null)
        (
          worldLanguageNative(f.gameLanguage!),
          GameListingFilters(system: f.system, tag: f.tag),
        ),
      if (f.system != null)
        (f.system!, GameListingFilters(gameLanguage: f.gameLanguage, tag: f.tag)),
      if (f.tag != null)
        (
          '#${f.tag}',
          GameListingFilters(gameLanguage: f.gameLanguage, system: f.system),
        ),
    ];
    return PillRow(
      trailing: StyledSoftButton(
        icon: Icons.tune,
        tooltip: l10n.marketplaceFilterButton,
        height: 40,
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          showDragHandle: true,
          builder: (ctx) => Padding(
            padding: EdgeInsets.fromLTRB(
                20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
            child: const SafeArea(top: false, child: _GameListingFilterBar()),
          ),
        ),
      ),
      children: [
        if (active.isEmpty)
          StyledPill(l10n.filterAll, selected: true, onTap: () {})
        else
          for (final (label, without) in active)
            StyledPill(label, selected: true, onTap: () => set(without)),
      ],
    );
  }
}

class _GameListingFilterBar extends ConsumerStatefulWidget {
  const _GameListingFilterBar();

  @override
  ConsumerState<_GameListingFilterBar> createState() => _GameListingFilterBarState();
}

class _GameListingFilterBarState extends ConsumerState<_GameListingFilterBar> {
  late final TextEditingController _systemCtrl;
  late final TextEditingController _tagCtrl;

  @override
  void initState() {
    super.initState();
    final f = ref.read(gameListingFiltersProvider);
    _systemCtrl = TextEditingController(text: f.system ?? '');
    _tagCtrl = TextEditingController(text: f.tag ?? '');
  }

  @override
  void dispose() {
    _systemCtrl.dispose();
    _tagCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final filters = ref.watch(gameListingFiltersProvider);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String?>(
                initialValue: filters.gameLanguage,
                isDense: true,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: l10n.listingFilterLanguage,
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(l10n.marketplaceFilterAny, style: const TextStyle(fontSize: 12)),
                  ),
                  ...worldLanguages.map((lang) => DropdownMenuItem(
                        value: lang.code,
                        child: Text(lang.native,
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis),
                      )),
                ],
                onChanged: (v) {
                  ref.read(gameListingFiltersProvider.notifier).state =
                      filters.copyWith(gameLanguage: v);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _systemCtrl,
                decoration: InputDecoration(
                  labelText: l10n.listingFilterSystem,
                  isDense: true,
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                ),
                style: const TextStyle(fontSize: 12),
                onSubmitted: (v) {
                  ref.read(gameListingFiltersProvider.notifier).state =
                      filters.copyWith(system: v.trim().isEmpty ? null : v.trim());
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _tagCtrl,
                decoration: InputDecoration(
                  labelText: l10n.listingFilterTag,
                  isDense: true,
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                ),
                style: const TextStyle(fontSize: 12),
                onSubmitted: (v) {
                  ref.read(gameListingFiltersProvider.notifier).state =
                      filters.copyWith(tag: v.trim().isEmpty ? null : v.trim().toLowerCase());
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: l10n.listingFilterClear,
              icon: Icon(Icons.filter_alt_off_outlined, size: 18, color: palette.sidebarLabelSecondary),
              onPressed: () {
                _systemCtrl.clear();
                _tagCtrl.clear();
                ref.read(gameListingFiltersProvider.notifier).state =
                    const GameListingFilters();
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _FeedGameListings extends ConsumerWidget {
  const _FeedGameListings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final listingsAsync = ref.watch(openGameListingsProvider);
    return listingsAsync.when(
      skipLoadingOnRefresh: true,
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => isOfflineError(e)
          ? ConnectionErrorView(
              onRetry: () => ref.invalidate(openGameListingsProvider))
          : SocialCard(
              child: Text(formatError(e),
                  style:
                      TextStyle(color: palette.dangerBtnBg, fontSize: 12)),
            ),
      data: (items) {
        if (items.isEmpty) {
          return SocialEmptyState(
            icon: Icons.groups_outlined,
            title: l10n.feedGameListsEmpty,
          );
        }
        return Column(
          children: [
            for (final l in items)
              Padding(
                padding: EdgeInsets.only(bottom: palette.isBook ? 0 : 12),
                child: ListingBannerCard.game(
                  listing: l,
                  onTap: () => ApplyListingDialog.show(context, listing: l),
                ),
              ),
          ],
        );
      },
    );
  }
}
