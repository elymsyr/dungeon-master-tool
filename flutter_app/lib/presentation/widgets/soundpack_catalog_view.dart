import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/soundpack_catalog_provider.dart';
import '../../core/utils/error_format.dart';
import '../../domain/entities/audio/soundpack_catalog.dart';
import '../../domain/entities/audio/world_soundpad.dart';
import '../l10n/app_localizations.dart';
import '../screens/social/social_shell.dart';
import '../theme/dm_tool_colors.dart';
import 'connection_error_view.dart';
import 'sound_card.dart';
import 'styled/kit.dart';

/// Renders the curated GitHub soundpack catalog as a column of cards, each with
/// a Get / Downloading… / Installed action. Embeddable inside an existing
/// scroll view (returns a [Column], not its own scrollable).
class SoundpackCatalogView extends ConsumerWidget {
  const SoundpackCatalogView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    final catalog = ref.watch(soundpackCatalogProvider);

    return catalog.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => isOfflineError(e)
          ? ConnectionErrorView(
              onRetry: () => ref.invalidate(soundpackCatalogProvider))
          : SocialCard(
              child: Text(formatError(e),
                  style:
                      TextStyle(fontSize: 12, color: palette.dangerBtnBg)),
            ),
      data: (packs) {
        if (packs.isEmpty) {
          return SocialEmptyState(
            icon: Icons.library_music_outlined,
            title: l10n.soundpacksEmpty,
            subtitle: l10n.soundpacksEmptySub,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (palette.isStyled) ...[
              const SizedBox(height: 28),
              StyledSection(l10n.filterSoundpacks),
            ],
            for (final pack in packs)
              _SoundpackCard(pack: pack, palette: palette),
          ],
        );
      },
    );
  }
}

class _SoundpackCard extends ConsumerWidget {
  final SoundpackCatalogEntry pack;
  final DmToolColors palette;
  const _SoundpackCard({required this.pack, required this.palette});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final installedIds = ref.watch(installedSoundpackIdsProvider);
    final installed = pack.kind == SoundpackKind.library
        ? pack.entries.isNotEmpty &&
            pack.entries.every((e) => installedIds.contains(e.id))
        : installedIds.contains(pack.id);
    final status = ref.watch(
        soundpackDownloadProvider.select((m) => m[pack.id])) ??
        const SoundpackDownloadStatus();

    final preview = ref.watch(soundPreviewProvider);
    final mine = preview.packId == pack.id;
    return SoundCard(
      kind: _kindOf(pack),
      name: pack.name.isEmpty ? pack.id : pack.name,
      meta: _meta(),
      description: pack.description ?? '',
      coverAsset: soundpackCoverAsset(pack.id),
      playing: mine && !preview.loading,
      loading: mine && preview.loading,
      // Paketin ilk sesini indirmeden dinletir.
      onListen: () async {
        final messenger = ScaffoldMessenger.of(context);
        final error =
            await ref.read(soundPreviewProvider.notifier).toggle(pack);
        if (error != null) {
          messenger
              .showSnackBar(SnackBar(content: Text(formatError(error))));
        }
      },
      actions: [_action(context, ref, l10n, installed, status)],
    );
  }

  String _meta() {
    final parts = <String>[];
    final author = displayPackAuthor(pack.author);
    if (author != null) parts.add(author);
    if (pack.sizeBytes > 0) parts.add(humanSize(pack.sizeBytes));
    return parts.join(' · ');
  }

  Widget _action(
    BuildContext context,
    WidgetRef ref,
    L10n l10n,
    bool installed,
    SoundpackDownloadStatus status,
  ) {
    final done = installed || status.phase == SoundpackDownloadPhase.done;
    if (done) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle, size: 16, color: palette.featureCardAccent),
          const SizedBox(width: 4),
          Text(l10n.soundpackInstalled,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: palette.tabText)),
        ],
      );
    }

    if (status.phase == SoundpackDownloadPhase.downloading) {
      final pct = (status.progress * 100).round();
      return SizedBox(
        width: 92,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: palette.br,
              child: LinearProgressIndicator(
                value: status.progress > 0 ? status.progress : null,
                minHeight: 5,
                backgroundColor: palette.featureCardBorder,
                color: palette.featureCardAccent,
              ),
            ),
            const SizedBox(height: 4),
            Text('${l10n.soundpackDownloading} $pct%',
                style: TextStyle(
                    fontSize: 10, color: palette.sidebarLabelSecondary)),
          ],
        ),
      );
    }

    final isError = status.phase == SoundpackDownloadPhase.error;
    if (palette.isStyled) {
      return StyledSoftButton(
        icon: isError ? Icons.refresh : Icons.download_outlined,
        label: isError ? l10n.soundpackRetry : l10n.soundpackGet,
        height: 40,
        color: isError ? palette.dangerInk : null,
        onTap: () =>
            ref.read(soundpackDownloadProvider.notifier).download(pack),
      );
    }
    return ElevatedButton(
      onPressed: () => ref
          .read(soundpackDownloadProvider.notifier)
          .download(pack),
      style: ElevatedButton.styleFrom(
        backgroundColor:
            isError ? palette.dangerBtnBg : palette.primaryBtnBg,
        foregroundColor:
            isError ? palette.dangerBtnText : palette.primaryBtnText,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        minimumSize: const Size(0, kSoundActionSize),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: palette.br),
      ),
      child: Text(isError ? l10n.soundpackRetry : l10n.soundpackGet,
          style: const TextStyle(fontSize: 12)),
    );
  }

  static WorldSoundKind _kindOf(SoundpackCatalogEntry pack) {
    if (pack.kind == SoundpackKind.theme) return WorldSoundKind.theme;
    return pack.entries.every((e) => e.category == 'sfx')
        ? WorldSoundKind.sfx
        : WorldSoundKind.ambience;
  }
}
