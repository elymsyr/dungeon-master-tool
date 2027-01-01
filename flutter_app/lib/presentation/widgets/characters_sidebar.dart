import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../application/providers/auth_provider.dart';
import '../../application/providers/campaign_provider.dart';
import '../../application/providers/character_claim_provider.dart';
import '../../application/providers/character_provider.dart';
import '../../application/providers/entity_provider.dart' show entityProvider;
import '../../application/providers/global_loading_provider.dart';
import '../../application/providers/online_worlds_provider.dart';
import '../../application/providers/role_provider.dart';
import '../../application/providers/ui_state_provider.dart';
import '../../application/services/builtin_srd_entities.dart';
import '../../application/services/package_source_entities.dart';
import '../../domain/entities/character.dart';
import '../../domain/entities/character_ext.dart';
import '../../domain/entities/entity.dart';
import '../l10n/app_localizations.dart';
import '../screens/characters/character_editor_screen.dart';
import '../theme/dm_tool_colors.dart';
import 'character_add_menu.dart';
import 'character_stat_chips.dart';
import 'metadata_list_tile.dart';
import 'styled/kit.dart';
import 'styled/pane.dart';
import 'world_characters_view.dart';
import 'styled/reading_text.dart';

/// Right-sidebar character workspace. Mirrors the player tab layout: 3
/// sections (Your / Available to Claim / Other) for online worlds via
/// [WorldCharactersView] with `dmMode: true`. Offline / solo worlds keep
/// the legacy local-list fallback. Tap → embeds [CharacterEditorScreen] in
/// the sidebar pane.
class CharactersSidebar extends ConsumerStatefulWidget {
  final DmToolColors palette;

  /// Optional callback invoked when the user taps a character whose
  /// `worldName` matches the active campaign. MainScreen wires this to
  /// surface the character inline (Database tab + selected entity).
  final void Function(String characterId)? onOpenCharacter;

  const CharactersSidebar({
    super.key,
    required this.palette,
    this.onOpenCharacter,
  });

  @override
  ConsumerState<CharactersSidebar> createState() => _CharactersSidebarState();
}

class _CharactersSidebarState extends ConsumerState<CharactersSidebar> {

  void _openInline(String id) {
    final inline = widget.onOpenCharacter;
    if (inline != null) {
      inline(id);
      return;
    }
    ref
        .read(uiStateProvider.notifier)
        .update((s) => s.copyWith(charactersSidebarInlineId: id));
  }

  void _closeInline() {
    ref
        .read(uiStateProvider.notifier)
        .update((s) => s.copyWith(charactersSidebarInlineId: null));
  }

  @override
  Widget build(BuildContext context) {
    // Global (dünya başına restore edilen) alanı izle: dünya değişince
    // önceki dünyanın karakteri açık kalmasın.
    final inlineId = ref.watch(
        uiStateProvider.select((s) => s.charactersSidebarInlineId));
    if (inlineId != null) {
      return CharacterEditorScreen(
        characterId: inlineId,
        onClose: _closeInline,
      );
    }
    return _build(widget.palette);
  }

  Widget _build(DmToolColors palette) {
    final activeWorld = ref.watch(activeCampaignProvider);
    final worldId = ref.watch(activeCampaignIdProvider).valueOrNull;
    final onlineIds = ref.watch(onlineWorldIdsProvider);
    final isOnline = worldId != null && onlineIds.contains(worldId);

    return Column(
      children: [
        _SidebarHeader(
          palette: palette,
          activeWorld: activeWorld,
          worldName: ref.watch(activeWorldNameProvider).valueOrNull,
          onOpen: _openInline,
        ),
        Expanded(
          child: isOnline
              ? WorldCharactersView(
                  palette: palette,
                  worldId: worldId,
                  dmMode: true,
                  onOpen: _openInline,
                  padding: EdgeInsets.all(palette.isStyled ? 16 : 8),
                )
              : _OfflineCharacterList(
                  palette: palette,
                  activeWorld: activeWorld,
                  onOpen: _openLocalCharacter,
                ),
        ),
      ],
    );
  }

  /// Offline path: keep the legacy load-cross-world behavior so picking a
  /// linked character from another world still opens correctly.
  Future<void> _openLocalCharacter(Character c) async {
    final worldId = c.worldId;
    String worldName = '';
    if (worldId != null) {
      final infos =
          ref.read(campaignInfoListProvider).valueOrNull ?? const [];
      worldName = c.resolvedWorldName(infos);
      if (worldName.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(L10n.of(context)!.charWorldNotFound),
          ),
        );
        return;
      }
      final active = ref.read(activeCampaignProvider);
      if (active != worldId) {
        final ok = await withLoading(
          ref.read(globalLoadingProvider.notifier),
          'open-world-$worldId',
          L10n.of(context)!.loadingOpeningWorld(worldName),
          () => ref.read(activeCampaignProvider.notifier).load(worldId),
        );
        if (!mounted) return;
        if (!ok) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                  L10n.of(context)!.charWorldMissingOnDisk(worldName)),
            ),
          );
          return;
        }
      }
    }
    if (!mounted) return;
    final active = ref.read(activeCampaignProvider);
    final shouldEmbed = worldId != null && worldId == active;
    if (shouldEmbed) {
      _openInline(c.id);
      return;
    }
    context.push('/character/${c.id}');
  }
}

class _SidebarHeader extends StatelessWidget {
  final DmToolColors palette;
  final String? activeWorld;
  final String? worldName;
  final ValueChanged<String> onOpen;
  const _SidebarHeader({
    required this.palette,
    required this.activeWorld,
    required this.worldName,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    if (palette.isStyled) {
      return PaneHeader(
        L10n.of(context)!.tabCharacters,
        trailing: CharacterAddButton(
          palette: palette,
          activeWorld: activeWorld,
          onOpen: onOpen,
        ),
      );
    }
    // Match main center tab bar height (vertical:10 padding + ~18 icon row).
    // No bottom border — visually flush with content like the other tabs
    // (Database / Session / Mind Map / Map).
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: palette.tabBg,
      child: Row(
        children: [
          Icon(Icons.people, size: 18, color: palette.tabActiveText),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              activeWorld == null
                  ? L10n.of(context)!.tabCharacters
                  : L10n.of(context)!.playerCharactersTitleIn(worldName ?? ''),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: palette.tabActiveText,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          CharacterAddButton(
            palette: palette,
            activeWorld: activeWorld,
            dense: true,
            onOpen: onOpen,
          ),
        ],
      ),
    );
  }
}

/// Offline / solo-world fallback. No `world_characters` mirror — pull from
/// the local `characterListProvider` filtered to this world. Renders the
/// same compact-row + hamburger UI as [WorldCharactersView] so the DM
/// sidebar looks identical regardless of online state.
///
/// Hamburger menu offline-context items: Claim / Release, Remove from world.
/// Claim/release here is a purely local ownership patch — offline worlds have
/// no `world_characters` row to run the claim RPCs against, but ownership
/// still gates editing ([CharacterEditorScreen._canEdit]) and hub char-tab
/// visibility, so the toggle has to exist without multiplayer.
class _OfflineCharacterList extends ConsumerWidget {
  final DmToolColors palette;
  final String? activeWorld;
  final ValueChanged<Character> onOpen;
  const _OfflineCharacterList({
    required this.palette,
    required this.activeWorld,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final charactersAsync = ref.watch(characterListProvider);
    ref.watch(campaignRevisionProvider);
    // 039 model: world linkage kanon `worldId` (cloud `world_characters.world_id`
    // veya local Campaigns.id). Legacy `linked_character_ids` side-band kaldı —
    // sadece `worldName`/`worldId` üzerinden filter.
    final activeWorldId =
        ref.watch(activeCampaignIdProvider).valueOrNull;

    return charactersAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            L10n.of(context)!.hubErrorGeneric('$e'),
            style: TextStyle(color: palette.dangerBtnBg),
          ),
        ),
      ),
      data: (all) {
        final scoped = activeWorldId == null
            ? const <Character>[]
            : (all
                    .where((c) => c.worldId == activeWorldId)
                    .toList()
                  ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt)));
        if (scoped.isEmpty && palette.isStyled) {
          return Center(
            child: StyledEmpty(
              icon: Icons.person_add_alt_1,
              text: activeWorld == null
                  ? L10n.of(context)!.charsOpenWorld
                  : L10n.of(context)!.charsNoneInWorld,
            ),
          );
        }
        if (scoped.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                activeWorld == null
                    ? L10n.of(context)!.charsOpenWorld
                    : L10n.of(context)!.charsNoneInWorld,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.sidebarLabelSecondary,
                  fontSize: 12,
                ),
              ),
            ),
          );
        }
        return ListView.separated(
          padding: palette.isStyled
              ? const EdgeInsets.fromLTRB(16, 8, 16, 100)
              : const EdgeInsets.all(8),
          itemCount: scoped.length,
          separatorBuilder: (_, _) =>
              SizedBox(height: palette.isBook ? 0 : (palette.isStyled ? 10 : 6)),
          itemBuilder: (context, i) {
            final c = scoped[i];
            return _OfflineCharacterRow(
              palette: palette,
              character: c,
              onOpen: () => onOpen(c),
            );
          },
        );
      },
    );
  }
}

class _OfflineCharacterRow extends ConsumerStatefulWidget {
  final DmToolColors palette;
  final Character character;
  final VoidCallback onOpen;
  const _OfflineCharacterRow({
    required this.palette,
    required this.character,
    required this.onOpen,
  });

  @override
  ConsumerState<_OfflineCharacterRow> createState() =>
      _OfflineCharacterRowState();
}

class _OfflineCharacterRowState
    extends ConsumerState<_OfflineCharacterRow> {
  bool _busy = false;

  Future<void> _runBusy(Future<void> Function() body) async {
    setState(() => _busy = true);
    try {
      await body();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeFromWorld() async {
    final c = widget.character;
    final palette = widget.palette;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(L10n.of(context)!.removeFromWorldTitle),
        content: Text(
          L10n.of(context)!.charRemoveFromWorldBody(c.entity.name),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(L10n.of(context)!.btnCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: palette.dangerBtnBg,
              foregroundColor: palette.dangerBtnText,
            ),
            child: Text(L10n.of(context)!.btnRemove),
          ),
        ],
      )),
    );
    if (confirmed != true) return;
    await _runBusy(() async {
      // 039 model: world linkage canonical `world_characters` row. `remove_from_world`
      // RPC server-side branch'i halleder:
      //   - owner varsa → world_id NULL (UPDATE event)
      //   - owner yoksa → DELETE event (CHECK violation olurdu)
      // CDC echo'su local Character'ın worldId/worldName'ini patch eder.
      // Auth-always invariant altında `svc != null`; gerçek offline'da
      // (Supabase config yok) manuel patch.
      final svc = ref.read(characterClaimServiceProvider);
      if (svc != null) {
        try {
          await svc.removeFromWorld(c.id);
        } catch (e) {
          // RPC fail ederse manuel patch'e düş — örn. row hâlâ migrate olmamış
          // legacy local-only karakter.
        }
      }
      await ref
          .read(characterListProvider.notifier)
          .update(c.copyWith(worldId: null));
    });
  }

  /// Local-only ownership patch. Offline worlds are not mirrored, so there
  /// is nothing to reconcile with the server — `update()` persists it like
  /// any other edit.
  Future<void> _setOwner(String? ownerId) => _runBusy(() => ref
      .read(characterListProvider.notifier)
      .update(widget.character.copyWith(ownerId: ownerId)));

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final c = widget.character;
    final selfUid = ref.watch(authProvider)?.uid;
    final activeWorldId =
        ref.watch(activeCampaignIdProvider).valueOrNull;
    final builtin = ref.watch(builtinSrdEntitiesProvider);
    // Alan düzenlemeleri map'i yerinde değiştirip yeni instance ürettiği için
    // filtresiz `watch` her tuş vuruşunda bu ağacı yeniden build ediyordu.
    // Yalnız ekle/çıkar (length) izlenir; gövde `read` ile okunur — karakter
    // editöründeki `_readEntitiesFor` ile aynı, belgelenmiş takas.
    ref.watch(entityProvider.select((m) => m.length));
    final campaign = ref.read(entityProvider);
    final Map<String, Entity> base;
    if (c.worldId == null || c.worldId != activeWorldId) {
      base = builtin;
    } else {
      base = campaign.isEmpty
          ? builtin
          : UnmodifiableMapView<String, Entity>(
              CombinedMapView<String, Entity>([campaign, builtin]),
            );
    }
    final entities = withCharacterPackages(ref.watch, base, c);
    final chips = CharacterStatChips(
              lines: characterChipLines(
                context,
                ref,
                c,
                entities,
                ownerLabel: resolveCharacterOwnerLabel(ref, c),
              ),
              palette: palette,
              compact: true,
            );
    final trailing = _busy
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : PopupMenuButton<String>(
                    tooltip: L10n.of(context)!.sessionActions,
                    icon: Icon(Icons.more_vert,
                        size: 18, color: palette.sidebarLabelSecondary),
                    padding: EdgeInsets.zero,
                    splashRadius: 18,
                    onSelected: (v) async {
                      switch (v) {
                        case 'claim':
                          await _setOwner(ref.read(authProvider)?.uid);
                        case 'release':
                          // Guest'in yazacak uid'i yok; `null` onun için
                          // "benim" demek olurdu — marker ile release edilir.
                          await _setOwner(ref.read(authProvider) == null
                              ? kGuestReleasedOwnerId
                              : null);
                        case 'remove':
                          await _removeFromWorld();
                      }
                    },
                    itemBuilder: (_) => [
                      if (!c.isOwnedBy(selfUid))
                        PopupMenuItem(
                          value: 'claim',
                          child: Row(children: [
                            Icon(Icons.person_add_alt,
                                size: 16, color: palette.sidebarLabelSecondary),
                            const SizedBox(width: 8),
                            Text(L10n.of(context)!.charBtnClaim),
                          ]),
                        ),
                      if (c.isOwnedBy(selfUid))
                        PopupMenuItem(
                          value: 'release',
                          child: Row(children: [
                            Icon(Icons.person_remove_alt_1,
                                size: 16, color: palette.sidebarLabelSecondary),
                            const SizedBox(width: 8),
                            Text(L10n.of(context)!.charBtnRelease),
                          ]),
                        ),
                      if (c.worldId != null)
                        PopupMenuItem(
                          value: 'remove',
                          child: Row(children: [
                            Icon(Icons.exit_to_app,
                                size: 16, color: palette.dangerBtnBg),
                            const SizedBox(width: 8),
                            Text(L10n.of(context)!.removeFromWorld),
                          ]),
                        ),
                    ],
                  );
    if (palette.isStyled) {
      return PersonRow(
        name: c.entity.name,
        subtitle: c.templateName,
        art: ArtSource(path: c.entity.imagePath, icon: Icons.person),
        info: chips,
        onTap: _busy ? null : widget.onOpen,
        trailing: trailing,
      );
    }
    return InkWell(
      borderRadius: palette.br,
      onTap: _busy ? null : widget.onOpen,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 140),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: palette.featureCardBg,
            borderRadius: palette.br,
            border: Border.all(color: palette.featureCardBorder),
          ),
          child: MetadataListTile(
            icon: Icons.person,
            name: c.entity.name,
            subtitle: c.templateName,
            description: c.entity.description,
            tags: c.entity.tags,
            coverImagePath: c.entity.imagePath,
            isSelected: false,
            palette: palette,
            layout: MetadataTileLayout.leftAvatar,
            onSettings: () {},
            infoChips: chips,
            trailingControl: trailing,
          ),
        ),
      ),
    );
  }
}
