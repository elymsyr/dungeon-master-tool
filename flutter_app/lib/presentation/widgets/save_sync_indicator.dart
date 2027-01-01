
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../application/providers/account_gate.dart';
import '../../application/providers/auth_provider.dart';
import '../../application/providers/campaign_provider.dart';
import '../../application/providers/character_provider.dart'
    show characterByIdProvider, characterListProvider, onlineCharacterIdsProvider;
import '../../application/providers/cloud_push_provider.dart';
import '../../application/providers/cloud_sync_status_provider.dart';
import '../../application/providers/connectivity_provider.dart';
import '../../application/providers/online_worlds_provider.dart';
import '../../application/providers/package_provider.dart' show activePackageProvider;
import '../../application/providers/save_state_provider.dart';
import '../../application/providers/role_provider.dart';
import '../../application/providers/world_membership_provider.dart';
import '../../application/providers/world_mirror_provider.dart';
import '../../application/providers/world_online_status_provider.dart';
import '../../core/utils/error_format.dart';
import '../../domain/entities/character_ext.dart';
import '../../domain/entities/online/world_role.dart';
import '../../data/database/database_provider.dart';
import '../../data/repositories/package_repository_impl.dart'
    show isFreePackageState;
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import 'online_world_widgets.dart';
import 'save_info_section.dart';
import 'save_sync_shared.dart';
import 'styled/reading_text.dart';

/// AppBar'da save + cloud sync durumunu gösteren unified indicator.
/// Tap → center dialog (ayarlar, aksiyonlar, storage, sync results).
///
/// [compact] true ise (hub screen) sadece storage bilgisi gösterilir.
/// false ise (main screen / inside world) tam panel açılır.
class SaveSyncIndicator extends ConsumerWidget {
  final bool compact;

  /// Package screen overrides `activeCampaignProvider` with the package name,
  /// so without this flag the dialog would treat a package as a world:
  /// multiplayer button + `worlds` row lookup for the save time.
  final bool isPackage;
  const SaveSyncIndicator({
    super.key,
    this.compact = false,
    this.isPackage = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;

    // Compact (hub) mode: independent of any item's sync state — just a
    // static save icon that opens the panel.
    if (compact) {
      return IconButton(
        icon: Icon(Icons.save, size: 20, color: palette.sidebarLabelSecondary),
        tooltip: L10n.of(context)!.btnSave,
        onPressed: () => _showSaveSyncDialog(context, ref, compact: true),
      );
    }

    // Full (inside item) mode: the active item's local save state, and for
    // an online item its cloud state (Faz 9).
    final l10n = L10n.of(context)!;
    final saveStatus = ref.watch(saveStateProvider);
    final key = ref.watch(activeCampaignProvider);
    final cloud = key == null
        ? null
        : ref.watch(cloudSyncStatusProvider.select((m) => m[key]));
    final problems = cloud?.problemCount ?? 0;
    final (icon, color, tip, spin) = _look(
        l10n, palette, Theme.of(context).colorScheme.primary,
        saveStatus, cloud);

    return IconButton(
      icon: spin
          ? SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            )
          : Badge(
              isLabelVisible: problems > 0,
              label: Text('$problems'),
              backgroundColor: palette.dangerBtnBg,
              child: Icon(icon, size: 20, color: color),
            ),
      tooltip: tip,
      onPressed: () => _showSaveSyncDialog(context, ref, compact: false),
    );
  }

  /// Sıra önem sırası: hata kalıcı ve her şeyin üstünde; çevrimdışı birikme
  /// yerel kaydın üstünde, çünkü yerel kayıt onu bilmiyor.
  static (IconData, Color, String, bool) _look(L10n l10n, DmToolColors palette,
      Color primary, SaveStatus save, CloudSyncStatus? cloud) {
    final muted = palette.sidebarLabelSecondary;
    final problems = cloud?.problemCount ?? 0;
    if (problems > 0) {
      return (Icons.sync_problem, palette.dangerBtnBg,
          l10n.cloudSyncTooltipProblems(problems), false);
    }
    if (cloud?.offline ?? false) {
      return (Icons.cloud_off, muted, l10n.cloudSyncTooltipPending, false);
    }
    if (save == SaveStatus.saving) {
      return (Icons.save, primary, l10n.saveTooltipSaving, true);
    }
    if (save == SaveStatus.dirty) {
      return (Icons.save_outlined, primary, l10n.saveTooltipSaving, false);
    }
    if (cloud?.syncing ?? false) {
      return (Icons.cloud_sync, primary, l10n.cloudSyncTooltipSyncing, false);
    }
    if (cloud != null) {
      return (Icons.cloud_done, muted, l10n.cloudSyncTooltipSynced, false);
    }
    return (Icons.save, muted, l10n.saveTooltipSaved, false);
  }

  void _showSaveSyncDialog(BuildContext context, WidgetRef ref, {bool compact = false}) {
    showDialog(
      context: context,
      builder: (ctx) => _SaveSyncDialog(compact: compact, isPackage: isPackage),
    );
  }
}

// ── Dialog ──────────────────────────────────────────────────────────

class _SaveSyncDialog extends ConsumerWidget {
  final bool compact;
  final bool isPackage;
  const _SaveSyncDialog({this.compact = false, this.isPackage = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final hasCloud = ref.watch(hasAccountProvider);

    return ReadingText(child: Dialog(
      shape: RoundedRectangleBorder(borderRadius: palette.cbr),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Title ──
                Row(
                  children: [
                    Icon(
                      Icons.save,
                      size: 20,
                      color: palette.tabActiveText,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      L10n.of(context)!.saveAndSync,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: palette.tabActiveText,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => Navigator.pop(context),
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // ── Active item info (full mode only) ──
                if (!compact) ...[
                  _ActiveItemSaveInfo(palette: palette, isPackage: isPackage),
                  _CloudSyncInfo(palette: palette, isPackage: isPackage),
                ],

                // ── Actions (full mode only) — packages never go multiplayer ──
                if (!compact && !isPackage) ...[
                  _SectionLabel('Actions', palette),
                  const SizedBox(height: 8),
                  _ActionsRow(
                    palette: palette,
                    hasCloud: hasCloud,
                  ),

                  // ── Online world panel: invite code + members ──
                  _OnlineWorldPanel(palette: palette),
                ],

                // ── Paket online anahtarı (Faz 4b) ──
                // Paket multiplayer olmuyor; buradaki tek şey "bulutta bir
                // kopyası dursun mu" — dünyanınkiyle aynı watermark push'u.
                if (!compact && isPackage) ...[
                  _SectionLabel('Actions', palette),
                  const SizedBox(height: 8),
                  PackageOnlineRow(palette: palette),
                  const SizedBox(height: 16),
                ],

                // ── Compact mode hint ──
                if (compact)
                  Text(
                    L10n.of(context)!.saveSyncOpenWorld,
                    style: TextStyle(
                      fontSize: 12,
                      color: palette.sidebarLabelSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ));
  }

}

// ── Helper widgets ──────────────────────────────────────────────────

typedef _SectionLabel = SectionLabel;

/// Online world panel — invite code (copy + regenerate) ve member listesini
/// gösterir. World offline iken hiçbir şey render etmez.
class _OnlineWorldPanel extends ConsumerWidget {
  final DmToolColors palette;
  const _OnlineWorldPanel({required this.palette});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final worldId = ref.watch(activeCampaignProvider);
    if (worldId == null) return const SizedBox.shrink();
    final onlineIds = ref.watch(onlineWorldIdsProvider);
    if (!onlineIds.contains(worldId)) return const SizedBox.shrink();
    final role =
        ref.watch(currentWorldRoleProvider).valueOrNull ?? WorldRole.none;

    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (role == WorldRole.dm) ...[
            OnlineSectionLabel('Invite Code', palette),
            const SizedBox(height: 8),
            InviteCodeRow(palette: palette, worldId: worldId),
            const SizedBox(height: 16),
          ],
          OnlineSectionLabel('Members', palette),
          const SizedBox(height: 8),
          MembersList(worldId: worldId, palette: palette),
        ],
      ),
    );
  }
}

// _InviteCodeRow / _MemberRow extracted to online_world_widgets.dart so the
// world-settings online panel can render the same shape.

/// Faz 9 — online öğenin bulut hali: son eşitleme, çevrimdışı birikme ve
/// sorunlar; sorun ya da birikme varsa elle yeniden deneme. Öğe online
/// değilse hiçbir şey çizmez.
class _CloudSyncInfo extends ConsumerWidget {
  final DmToolColors palette;
  final bool isPackage;
  const _CloudSyncInfo({required this.palette, required this.isPackage});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = ref.watch(activeCampaignProvider);
    final s = key == null
        ? null
        : ref.watch(cloudSyncStatusProvider.select((m) => m[key]));
    if (key == null || s == null) return const SizedBox.shrink();
    final l10n = L10n.of(context)!;
    final muted = palette.sidebarLabelSecondary;
    final synced = s.syncedAt;
    final line = s.syncing
        ? l10n.cloudSyncTooltipSyncing
        : s.offline
            ? l10n.cloudSyncTooltipPending
            : synced == null
                ? l10n.cloudSyncNotYet
                : l10n.cloudSyncLastSynced(
                    DateFormat.Hm().format(synced.toLocal()));
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.cloud_outlined, size: 14, color: muted),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.cloudSyncSection,
                    style: TextStyle(
                        fontSize: 10, color: muted, letterSpacing: 0.3)),
                const SizedBox(height: 1),
                Text(line,
                    style:
                        TextStyle(fontSize: 12, color: palette.tabActiveText)),
                for (final e in s.problems.entries)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(_problemText(l10n, e.key, e.value),
                        style: TextStyle(
                            fontSize: 12, color: palette.dangerBtnBg)),
                  ),
                if (!s.syncing && (s.offline || s.problems.isNotEmpty))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: _ActionButton(
                      icon: Icons.refresh,
                      label: l10n.cloudSyncRetry,
                      palette: palette,
                      onPressed: () {
                        final pump = ref.read(cloudPushPumpProvider);
                        isPackage ? pump.syncPackage(key) : pump.catchUp(key);
                      },
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _problemText(
          L10n l10n, CloudSyncIssue kind, CloudSyncProblem p) =>
      switch (kind) {
        CloudSyncIssue.push => p.error == null
            ? l10n.cloudSyncProblemPushRejected(p.count)
            : l10n.cloudSyncProblemPush(p.error!),
        CloudSyncIssue.pull => l10n.cloudSyncProblemPull(p.error ?? ''),
        CloudSyncIssue.media => p.error == null
            ? l10n.cloudSyncProblemMediaFailed(p.count)
            : l10n.cloudSyncProblemMedia(p.error!),
        CloudSyncIssue.quota => l10n.worldMediaQuotaFull,
      };
}

/// Actions panel — active world/package için Sync (push + pull) +
/// Make Online toggle (sadece world). Auto-debounced lokal save row-level
/// PendingWriteBuffer tarafından otomatik fire'lanır; manuel Save butonu
/// kaldırıldı.
class _ActionsRow extends ConsumerWidget {
  final DmToolColors palette;
  final bool hasCloud;

  const _ActionsRow({
    required this.palette,
    required this.hasCloud,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final worldId = ref.watch(activeCampaignProvider);
    final packageName = ref.watch(activePackageProvider);
    final hasActive = worldId != null || packageName != null;
    if (!hasActive) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (worldId != null && hasCloud)
          _MakeOnlineButton(palette: palette),
      ],
    );
  }
}

/// Active world için online toggle. Online ise yeşil "Online · Auto-sync"
/// pill + sağında "Make Offline" küçük ikon. Offline ise "Make Online" CTA.
class _MakeOnlineButton extends ConsumerStatefulWidget {
  final DmToolColors palette;
  const _MakeOnlineButton({required this.palette});

  @override
  ConsumerState<_MakeOnlineButton> createState() => _MakeOnlineButtonState();
}

class _MakeOnlineButtonState extends ConsumerState<_MakeOnlineButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final palette = widget.palette;
    final worldId = ref.watch(activeCampaignProvider);
    if (worldId == null) return const SizedBox.shrink();
    final onlineIds = ref.watch(onlineWorldIdsProvider);
    final isOnline = onlineIds.contains(worldId);
    final role =
        ref.watch(currentWorldRoleProvider).valueOrNull ?? WorldRole.none;
    final isDm = role == WorldRole.dm;

    if (isOnline) {
      final label = isDm ? 'Multiplayer · DM' : 'Multiplayer · Player';
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: palette.successBtnBg.withValues(alpha: 0.15),
              borderRadius: palette.br,
              border: Border.all(color: palette.successBtnBg),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.cloud_done,
                    size: 14, color: palette.successBtnBg),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: palette.successBtnBg,
                  ),
                ),
              ],
            ),
          ),
          // Make Offline yalnızca DM'e açık — player unpublishing yapamaz
          // (RLS reddediyor). Buton player'a görünmüyor.
          if (isDm) ...[
            const SizedBox(width: 4),
            IconButton(
              tooltip: L10n.of(context)!.multiplayerOff,
              icon: const Icon(Icons.cloud_off, size: 16),
              onPressed: _busy ? null : () => _confirmOffline(worldId),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints:
                  const BoxConstraints(minWidth: 28, minHeight: 28),
            ),
          ],
        ],
      );
    }

    // Offline world → sadece DM "Make Online" yapabilir. Player rolündeki
    // user offline world görmemeli (joined world her zaman online'dır),
    // ama defansif olarak: sadece DM/none için butonu render et.
    if (role == WorldRole.player) return const SizedBox.shrink();

    return _ActionButton(
      icon: Icons.cloud_upload,
      label: _busy ? L10n.of(context)!.publishingEllipsis : L10n.of(context)!.multiplayerOn,
      onPressed: _busy ? null : () => _makeOnline(worldId),
      palette: palette,
    );
  }

  Future<void> _makeOnline(String worldId) async {
    // Online oynamak hesap ister; beta kapısı kalktı.
    if (!ref.read(hasAccountProvider)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.accountRequiredBody)),
      );
      return;
    }
    // Make Online publishWorld cloud yazımı yapar — internet zorunlu.
    final online = ref.read(connectivityStreamProvider).valueOrNull ?? true;
    if (!online) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(L10n.of(context)!.internetRequiredRetry),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    try {
      // Faz 5d — multiplayer açmak dünyanın tamamını, medya dahil, buluta
      // çıkarır. Gövde hub'daki ayar diyaloğuyla ortak.
      final data = await ref.read(campaignRepositoryProvider).load(worldId);
      if (!mounted) return;
      final published = await turnMultiplayerOn(
        context,
        ref,
        worldId,
        data: data,
        worldName: (data['world_name'] as String?) ?? worldId,
      );
      if (!published) return;
      ref.invalidate(worldOnlineStatusProvider(worldId));
      // First-publish path: the invite-code FutureProvider had already
      // resolved to null while the world was offline (NoOp branch /
      // ensureInvite RPC errored against the not-yet-created row). The
      // Riverpod cache held that null indefinitely so the panel showed
      // "members but no code" after the world flipped online. Force a
      // fresh ensure_world_invite RPC + invalidate so the panel surfaces
      // the code on the same screen tick the publish succeeds.
      try {
        await ref
            .read(worldMembershipServiceProvider)
            .ensureInvite(worldId);
      } catch (e) {
        debugPrint('makeOnline ensureInvite error: $e');
      }
      ref.invalidate(worldActiveInviteCodeProvider(worldId));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.worldNowOnline)),
      );
      await seedAndAnnounceWorldContent(context, ref, worldId);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.publishDialogFailed('$e'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmOffline(String worldId) async {
    // Make Offline cloud'dan dünyayı siler — internet zorunlu. Aksi halde
    // unpublishWorld başarısız olur, lokal "online" bayrağı düşer ama cloud
    // hâlâ açık kalır (state divergence). Bunu önle.
    final online = ref.read(connectivityStreamProvider).valueOrNull ?? true;
    if (!online) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            L10n.of(context)!.internetRequiredOffline,
          ),
        ),
      );
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(L10n.of(context)!.multiplayerOff),
        content: Text(
            L10n.of(context)!.multiplayerOffBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(L10n.of(context)!.btnCancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(L10n.of(context)!.multiplayerOff)),
        ],
      )),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    // Make Offline = kasıtlı; lokal Drift verisi korunmalı. unpublish'in
    // cascade DELETE CDC echo'su bu cihaza döndüğünde applier purge'ü
    // atlasın diye guard'ı kaydet.
    final mirror = ref.read(worldMirrorServiceProvider);
    mirror?.registerExpectedUnpublish(worldId);
    try {
      await ref
          .read(worldMembershipServiceProvider)
          .unpublishWorld(worldId);
      // Push durur. Damga da sıfırlanır: dünya yeniden online yapılırsa
      // kapalıyken yapılan düzenlemeler de dahil her şey bir kez daha gider.
      await ref.read(appDatabaseProvider).worldsDao.setOnline(worldId, false);
      ref.read(onlineWorldIdsProvider.notifier).remove(worldId);
      ref.read(cloudSyncStatusProvider.notifier).remove(worldId);
      ref.invalidate(worldOnlineStatusProvider(worldId));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.worldNowOffline)),
      );
    } catch (e) {
      // Unpublish başarısız → DELETE CDC gelmez, guard'ı bırak.
      mirror?.clearExpectedUnpublish(worldId);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.unpublishFailed('$e'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

typedef _ActionButton = ActionButton;

/// Shows the active item's local + cloud save info inside the full-mode
/// dialog. Detects the item type by watching [activeCampaignProvider] and
/// [activePackageProvider] — if neither is set, renders nothing.
class _ActiveItemSaveInfo extends ConsumerStatefulWidget {
  final DmToolColors palette;
  final bool isPackage;
  const _ActiveItemSaveInfo({required this.palette, this.isPackage = false});

  @override
  ConsumerState<_ActiveItemSaveInfo> createState() =>
      _ActiveItemSaveInfoState();
}

class _ActiveItemSaveInfoState extends ConsumerState<_ActiveItemSaveInfo> {
  Future<({String name, String id, String type, DateTime? updatedAt})?>?
      _infoFuture;

  @override
  void initState() {
    super.initState();
    _infoFuture = _resolveActive();
  }

  Future<({String name, String id, String type, DateTime? updatedAt})?>
      _resolveActive() async {
    final worldId = ref.read(activeCampaignProvider);
    final packageName = ref.read(activePackageProvider);

    if (worldId != null && !widget.isPackage) {
      final row =
          await ref.read(appDatabaseProvider).worldsDao.getById(worldId);
      return (
        name: row?.worldName ?? worldId,
        id: worldId,
        type: 'world',
        updatedAt: row?.updatedAt,
      );
    }
    if (packageName != null) {
      final row = await ref
          .read(appDatabaseProvider)
          .packagesDao
          .getByName(packageName);
      final data = ref.read(activePackageProvider.notifier).data;
      final packageId = (data?['package_id'] as String?) ??
          (data?['world_id'] as String?) ??
          packageName;
      return (
        name: packageName,
        id: packageId,
        type: 'package',
        updatedAt: row?.updatedAt,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    // Refresh on save-state transitions out of `saving` so the displayed
    // `updated_at` reflects the freshly-touched Drift row.
    ref.listen<SaveStatus>(saveStateProvider, (prev, next) {
      if (prev == SaveStatus.saving && next != SaveStatus.saving) {
        setState(() {
          _infoFuture = _resolveActive();
        });
      }
    });
    return FutureBuilder(
      future: _infoFuture,
      builder: (context, snapshot) {
        final info = snapshot.data;
        if (info == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _SectionLabel(info.name, widget.palette),
              const SizedBox(height: 6),
              SaveInfoSection(
                localUpdatedAt: info.updatedAt,
              ),
            ],
          ),
        );
      },
    );
  }
}




/// Paketin "bulutta dursun" anahtarı — dünyanın "multiplayer aç"ının paket
/// karşılığı (Faz 4b; 5e'den beri medyasıyla). Davet/üyelik yok: paket
/// kullanıcı kapsamlı, RLS `owner_id`'ye bakıyor.
///
/// İki giriş: Save & Sync diyaloğu (açık paket) ve hub'ın paket ayarları
/// ([packageId] ile, Faz 5e).
class PackageOnlineRow extends ConsumerStatefulWidget {
  final DmToolColors palette;

  /// Verilmezse açık paket.
  final String? packageId;
  const PackageOnlineRow({super.key, required this.palette, this.packageId});

  @override
  ConsumerState<PackageOnlineRow> createState() => _PackageOnlineRowState();
}

typedef _PackageRow = ({String id, String name, bool online, bool free});

class _PackageOnlineRowState extends ConsumerState<PackageOnlineRow> {
  bool _busy = false;
  Future<_PackageRow?>? _row;

  @override
  void initState() {
    super.initState();
    _row = _load();
  }

  Future<_PackageRow?> _load() async {
    final dao = ref.read(appDatabaseProvider).packagesDao;
    final id = widget.packageId;
    final name = ref.read(activePackageProvider);
    final row = id != null
        ? await dao.getById(id)
        : (name == null || name.isEmpty ? null : await dao.getByName(name));
    return row == null
        ? null
        : (
            id: row.id,
            name: row.name,
            online: row.isOnline,
            free: isFreePackageState(row.stateJson),
          );
  }

  void _reload() => setState(() => _row = _load());

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return FutureBuilder<_PackageRow?>(
      future: _row,
      builder: (context, snap) {
        final row = snap.data;
        if (row == null) return const SizedBox.shrink();
        if (row.free && !row.online) {
          return Text(
            l10n.freePackageNoOnline,
            style: TextStyle(
              fontSize: 12,
              color: widget.palette.sidebarLabelSecondary,
            ),
          );
        }
        if (row.online) {
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _OnlineBadge(l10n.packageIsOnline, widget.palette),
              const SizedBox(width: 4),
              IconButton(
                tooltip: l10n.packageOnlineOff,
                icon: const Icon(Icons.cloud_off, size: 16),
                onPressed: _busy ? null : () => _makeOffline(row),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints:
                    const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
            ],
          );
        }
        return _ActionButton(
          icon: Icons.cloud_upload,
          label: _busy ? l10n.publishingEllipsis : l10n.packageOnlineOn,
          onPressed: _busy ? null : () => _makeOnline(row.id),
          palette: widget.palette,
        );
      },
    );
  }

  /// Bulut yazımı: hesap + internet şart. Bayrak yerelde tutuluyor ki push
  /// kararı çevrimdışıyken de verilebilsin.
  ///
  /// Sıra `turnMultiplayerOn`'ınki (Faz 5e): ön hesap (medya kotaya
  /// sığmıyorsa hiçbir şey yayınlanmaz) → bayrak + tam push (paketin bulut
  /// satırı doğar; medyanın rezervasyonu ona bağlı) → bütün medya overlay'de
  /// → limiti aşanların listesi.
  Future<void> _makeOnline(String packageId) async {
    final l10n = L10n.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (!ref.read(hasAccountProvider)) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.accountRequiredBody)));
      return;
    }
    if (!(ref.read(connectivityStreamProvider).valueOrNull ?? true)) {
      messenger
          .showSnackBar(SnackBar(content: Text(l10n.internetRequiredRetry)));
      return;
    }
    setState(() => _busy = true);
    try {
      if (!await mediaFitsQuota(ref, messenger,
          (svc) => svc.packageMediaRefs(packageId), l10n.packageQuotaExceeded)) {
        return;
      }
      await ref.read(appDatabaseProvider).packagesDao.setOnline(packageId, true);
      final pump = ref.read(cloudPushPumpProvider);
      final res = await pump.pushPackage(full: true, packageId: packageId);
      debugPrint('paket online ilk push: ${res.pushed} satır, '
          '${res.rejected.length} red, hata: ${res.error}');
      if (res.error != null) {
        // Bayrak kalıyor: pompa bir sonraki uzlaştırmada yeniden dener
        // (medyası dahil), gösterge hatayı o zamana kadar taşır.
        messenger.showSnackBar(SnackBar(
            content: Text(l10n.publishDialogFailed(formatError(res.error!)))));
        return;
      }
      final (:report, :complete) = await uploadMediaWithProgress(
          ref,
          l10n.packageUploadingMedia,
          (onProgress) =>
              pump.syncPackageMedia(packageId, onProgress: onProgress));
      messenger.showSnackBar(SnackBar(
          content: Text(complete
              ? l10n.packageNowOnline
              : l10n.packageMediaIncomplete)));
      if (mounted) {
        await showTooLargeDialog(
            context, report?.tooLarge ?? const [], l10n.packageTooLargeBody);
      }
    } catch (e) {
      messenger
          .showSnackBar(SnackBar(content: Text(l10n.publishDialogFailed('$e'))));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _reload();
      }
    }
  }

  Future<void> _makeOffline(_PackageRow row) async {
    final l10n = L10n.of(context)!;
    if (!(ref.read(connectivityStreamProvider).valueOrNull ?? true)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.internetRequiredOffline)));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(l10n.packageOnlineOff),
        content: Text(l10n.packageOfflineBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.btnCancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.packageOnlineOff)),
        ],
      )),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      // Bulut satırı gidince medyası da gider: `world_media` CASCADE →
      // tahliye kuyruğu → cron R2'deki `packages/{id}/` önekini boşaltır.
      await ref.read(cloudPushServiceProvider)?.unpublishPackage(row.id);
      // Damga da sıfırlanır: yeniden açılırsa her şey bir kez daha gider.
      await ref
          .read(appDatabaseProvider)
          .packagesDao
          .setOnline(row.id, false);
      ref.read(cloudSyncStatusProvider.notifier).remove(row.name);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.packageNowOffline)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.unpublishFailed('$e'))));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _reload();
      }
    }
  }
}

/// "Online" rozeti — paketin ve karakterin anahtarı ortak.
class _OnlineBadge extends StatelessWidget {
  const _OnlineBadge(this.text, this.palette);
  final String text;
  final DmToolColors palette;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: palette.successBtnBg.withValues(alpha: 0.15),
          borderRadius: palette.br,
          border: Border.all(color: palette.successBtnBg),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_done, size: 14, color: palette.successBtnBg),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: palette.successBtnBg,
                ),
              ),
            ),
          ],
        ),
      );
}

/// Faz 5g — karakterin kendi "bulutta dursun" anahtarı: karakter ekranının
/// Save & Sync diyaloğunda ve hub'ın karakter ayarlarında. Online dünyadaki
/// karakter zorunlu online: anahtar kilitli görünür ve nedenini söyler.
///
/// Açmak tam tur gönderir (görselleriyle, `characters/{id}/`). Kapatmak
/// ("yerele al") bulut satırını ve medyasını siler; öbür cihazlar yerel
/// kopyalarını tutar.
class CharacterOnlineRow extends ConsumerStatefulWidget {
  final DmToolColors palette;
  final String characterId;
  const CharacterOnlineRow(
      {super.key, required this.palette, required this.characterId});

  @override
  ConsumerState<CharacterOnlineRow> createState() => _CharacterOnlineRowState();
}

class _CharacterOnlineRowState extends ConsumerState<CharacterOnlineRow> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    if (!ref.watch(hasAccountProvider)) return const SizedBox.shrink();
    final c = ref.watch(characterByIdProvider(widget.characterId));
    if (c == null) return const SizedBox.shrink();
    final worldId = c.worldId;
    final locked =
        worldId != null && ref.watch(onlineWorldIdsProvider).contains(worldId);
    if (locked) return _OnlineBadge(l10n.charOnlineLocked, widget.palette);
    // Turun kapısı sahiplik: başkasının ya da sahipsiz karakteri gitmez.
    if (!c.isOwnedBy(ref.watch(authProvider)?.uid)) {
      return const SizedBox.shrink();
    }
    final online =
        ref.watch(onlineCharacterIdsProvider).valueOrNull?.contains(c.id) ??
            false;
    if (online) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _OnlineBadge(l10n.charIsOnline, widget.palette),
          const SizedBox(width: 4),
          IconButton(
            tooltip: l10n.charOnlineOff,
            icon: const Icon(Icons.cloud_off, size: 16),
            onPressed: _busy ? null : _makeOffline,
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          ),
        ],
      );
    }
    return _ActionButton(
      icon: Icons.cloud_upload,
      label: _busy ? l10n.publishingEllipsis : l10n.charOnlineOn,
      onPressed: _busy ? null : _makeOnline,
      palette: widget.palette,
    );
  }

  bool _offline() =>
      !(ref.read(connectivityStreamProvider).valueOrNull ?? true);

  Future<void> _makeOnline() async {
    final l10n = L10n.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (_offline()) {
      messenger
          .showSnackBar(SnackBar(content: Text(l10n.internetRequiredRetry)));
      return;
    }
    setState(() => _busy = true);
    try {
      final ok = await ref
          .read(characterListProvider.notifier)
          .setOnline(widget.characterId, true);
      messenger.showSnackBar(SnackBar(
          content: Text(ok ? l10n.charNowOnline : l10n.charOnlineRejected)));
    } catch (e) {
      // Bayrak kalıyor: tur bir sonraki uzlaştırmada yeniden dener.
      messenger.showSnackBar(
          SnackBar(content: Text(l10n.publishDialogFailed(formatError(e)))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _makeOffline() async {
    final l10n = L10n.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    if (_offline()) {
      messenger
          .showSnackBar(SnackBar(content: Text(l10n.internetRequiredOffline)));
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(l10n.charOnlineOff),
        content: Text(l10n.charOfflineBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.btnCancel)),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.charOnlineOff)),
        ],
      )),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(characterListProvider.notifier)
          .setOnline(widget.characterId, false);
      messenger.showSnackBar(SnackBar(content: Text(l10n.charNowOffline)));
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.unpublishFailed('$e'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
