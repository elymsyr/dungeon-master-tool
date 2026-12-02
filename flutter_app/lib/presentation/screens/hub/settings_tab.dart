import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

import '../../../application/providers/admin_provider.dart';
import '../../../application/providers/auth_provider.dart';
import '../../../application/providers/campaign_provider.dart';
import '../../../application/providers/character_provider.dart';
import '../../../application/providers/content_translator_provider.dart';
import '../../../application/providers/locale_provider.dart';
import '../../../application/providers/package_provider.dart';
import '../../../application/providers/soundpad_provider.dart';
import '../../../application/providers/supporter_badges_provider.dart';
import '../../../application/providers/theme_provider.dart';
import '../../../application/providers/ui_state_provider.dart';
import '../../../core/config/app_paths.dart';
import '../../../core/utils/screen_type.dart';
import '../../../domain/entities/audio/audio_models.dart';
import '../../dialogs/delete_account_dialog.dart';
import '../../dialogs/theme_builder_dialog.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../theme/palettes.dart';
import '../../widgets/dice/dice_roll_view.dart';

/// Patreon section, scrolled into view from the Support dialog.
final patreonSectionKey = GlobalKey();

class SettingsTab extends ConsumerStatefulWidget {
  const SettingsTab({super.key, this.appearanceOnly = false});

  /// Yalnız tema, zar teması ve dil bölümleri.
  final bool appearanceOnly;

  /// Dünya/karakter/paket içinden açılan uygulama ayarları penceresi.
  static Future<void> show(BuildContext context) => showDialog<void>(
        context: context,
        builder: (ctx) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600, maxHeight: 700),
            child: const SettingsTab(appearanceOnly: true),
          ),
        ),
      );

  @override
  ConsumerState<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends ConsumerState<SettingsTab> {
  // H4: tab açılışında provider invalidate akışı kaldırıldı. Storage
  // istatistikleri (trash sayısı, sound library boyutu) zaten
  // ilgili provider'ların kendi lifecycle'ında refresh ediliyor; tab her
  // açılışında diskten yeniden okumak performans regresyonu yaratıyordu
  // (LazyIndexedStack tab'ı kalıcı tutuyor ama initState her sekme
  // dönüşünde tetikleniyordu). Manuel refresh için scaffold üstündeki
  // butonlar var.

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final currentTheme = ref.watch(themeProvider);
    final currentLocale = ref.watch(localeProvider);
    final l10n = L10n.of(context)!;
    final phone = isPhone(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- THEME ---
              Text(l10n.lblTheme, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: phone ? 2 : 4,
                  childAspectRatio: phone ? 2.4 : 2.2,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemCount: themeNames.length,
                itemBuilder: (context, i) {
                  final name = themeNames[i];
                  final p = themePalettes[name]!;
                  final isSelected = name == currentTheme;

                  return InkWell(
                    borderRadius: palette.br,
                    onTap: () => ref.read(themeProvider.notifier).setTheme(name),
                    child: Container(
                      decoration: BoxDecoration(
                        color: p.canvasBg,
                        borderRadius: palette.br,
                        border: Border.all(
                          color: isSelected ? p.featureCardAccent : palette.featureCardBorder,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          // Renk noktaları
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _dot(p.featureCardAccent),
                              _dot(p.nodeBgNote),
                              _dot(p.tokenBorderHostile),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            name[0].toUpperCase() + name.substring(1),
                            style: TextStyle(
                              fontSize: 10,
                              color: p.tabActiveText,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 32),

              // --- DICE THEME ---
              Text(l10n.lblDiceTheme, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
              const SizedBox(height: 12),
              Builder(builder: (context) {
                final diceTheme = ref.watch(uiStateProvider.select((s) => s.diceTheme));
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _diceLookList(l10n.diceLooksThemes, ['auto', ...themeNames.where(diceLooks.containsKey)], diceTheme, currentTheme, palette, l10n, phone),
                    const SizedBox(height: 12),
                    _diceLookList(l10n.diceLooksOthers, [...diceLooks.keys.where((k) => !themeNames.contains(k))], diceTheme, currentTheme, palette, l10n, phone),
                  ],
                );
              }),

              const SizedBox(height: 32),

              // --- LANGUAGE ---
              Text(l10n.lblLanguage, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
              const SizedBox(height: 12),
              RadioGroup<String>(
                groupValue: currentLocale.languageCode,
                onChanged: (v) {
                  if (v != null) {
                    ref.read(localeProvider.notifier).setLocale(v);
                  }
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: ['en', 'tr', 'de', 'fr'].map((code) {
                    final label = switch (code) {
                      'en' => 'English',
                      'tr' => 'Türkçe',
                      'de' => 'Deutsch',
                      'fr' => 'Français',
                      _ => code,
                    };
                    final isSelected = currentLocale.languageCode == code;
                    return ListTile(
                      leading: Radio<String>(value: code),
                      title: Text(label, style: TextStyle(
                        fontSize: 14,
                        color: palette.tabActiveText,
                        fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                      )),
                      onTap: () => ref.read(localeProvider.notifier).setLocale(code),
                      dense: true,
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 32),

              // --- SRD LANGUAGE --- (arayüz dilinden bağımsız; tablosu olan diller)
              Text(l10n.lblSrdLanguage, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
              const SizedBox(height: 12),
              Builder(builder: (context) {
                final srdLang = ref.watch(contentLanguageProvider);
                void set(String code) => ref.read(uiStateProvider.notifier).update((s) => s.copyWith(srdLanguage: code));
                return RadioGroup<String>(
                  groupValue: srdLang,
                  onChanged: (v) {
                    if (v != null) set(v);
                  },
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: const {'en': 'English', 'tr': 'Türkçe'}.entries.map((e) {
                      return ListTile(
                        leading: Radio<String>(value: e.key),
                        title: Text(e.value, style: TextStyle(
                          fontSize: 14,
                          color: palette.tabActiveText,
                          fontWeight: srdLang == e.key ? FontWeight.w600 : FontWeight.normal,
                        )),
                        onTap: () => set(e.key),
                        dense: true,
                      );
                    }).toList(),
                  ),
                );
              }),
              const SizedBox(height: 32),

              // Uygulama ayarları penceresi yalnız tema/zar/dil gösterir.
              if (!widget.appearanceOnly) ...[
              // --- VOLUME ---
              Text(l10n.settingsVolume, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.volume_down, color: palette.tabText, size: 20),
                  Expanded(
                    child: Slider(
                      value: ref.watch(uiStateProvider).volume,
                      onChanged: (v) => ref.read(uiStateProvider.notifier).update((s) => s.copyWith(volume: v)),
                    ),
                  ),
                  Icon(Icons.volume_up, color: palette.tabText, size: 20),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 40,
                    child: Text(
                      '${(ref.watch(uiStateProvider).volume * 100).round()}%',
                      style: TextStyle(fontSize: 12, color: palette.tabText),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 32),

              // --- SOUND LIBRARY ---
              _SoundLibrarySection(palette: palette),

              const SizedBox(height: 32),

              // --- DATA PATH ---
              Text(l10n.settingsData, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
              const SizedBox(height: 12),
              _pathRow(l10n.dataPathRoot, AppPaths.dataRoot, palette),
              _pathRow(l10n.dataPathWorlds, AppPaths.worldsDir, palette),
              _pathRow(l10n.dataPathCache, AppPaths.cacheDir, palette),
              const SizedBox(height: 8),
              _DataPathActions(path: AppPaths.dataRoot, palette: palette),

              const SizedBox(height: 32),

              // --- TRASH ---
              ref.watch(trashListProvider).when(
                data: (items) => Row(
                  children: [
                    Expanded(
                      child: Text(l10n.settingsTrash, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
                    ),
                    if (items.isNotEmpty)
                      TextButton.icon(
                        icon: Icon(Icons.delete_sweep, size: 18, color: palette.dangerBtnBg),
                        label: Text(l10n.trashEmptyAll, style: TextStyle(color: palette.dangerBtnBg)),
                        onPressed: () => _emptyTrash(context, ref, items, palette),
                      ),
                  ],
                ),
                loading: () => Text(l10n.settingsTrash, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
                error: (_, _) => Text(l10n.settingsTrash, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
              ),
              const SizedBox(height: 12),
              ref.watch(trashListProvider).when(
                data: (items) => items.isEmpty
                    ? Text(l10n.trashEmpty, style: TextStyle(fontSize: 12, color: palette.sidebarLabelSecondary))
                    : ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: items.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 4),
                        itemBuilder: (context, index) {
                          final item = items[index];
                          final daysAgo = DateTime.now().difference(item.deletedAt).inDays;
                          final daysLeft = 30 - daysAgo;
                          final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(item.deletedAt);
                          return Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: palette.featureCardBg,
                              borderRadius: palette.br,
                              border: Border.all(color: palette.featureCardBorder),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                item.type == 'Template'
                                    ? Icons.description
                                    : item.type == 'Package'
                                        ? Icons.inventory_2
                                        : item.type == 'Character'
                                            ? Icons.person
                                            : Icons.public,
                                size: 16,
                                color: palette.tabText,
                              ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(item.originalName, style: TextStyle(fontSize: 13, color: palette.tabActiveText)),
                                      Text(
                                        '${item.type} · $dateStr · ${daysLeft > 0 ? l10n.trashAutoDeleteIn(daysLeft) : l10n.trashPendingCleanup}',
                                        style: TextStyle(fontSize: 10, color: palette.sidebarLabelSecondary),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: Icon(Icons.restore, size: 18, color: palette.successBtnBg),
                                  tooltip: l10n.btnRestore,
                                  onPressed: () => _restoreTrashItem(context, ref, item, palette),
                                ),
                                IconButton(
                                  icon: Icon(Icons.delete_forever, size: 18, color: palette.dangerBtnBg),
                                  tooltip: l10n.trashDeleteTitle,
                                  onPressed: () => _permanentlyDeleteTrashItem(context, ref, item, palette),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text(L10n.of(context)!.hubErrorGeneric('$e')),
              ),

              // --- DANGER ZONE --- (yalnız oturum açıkken; en altta, kazara
              // dokunuşun en uzak olduğu yer)
              if (ref.watch(authProvider) != null) ...[
                const SizedBox(height: 40),
                const Divider(),
                const SizedBox(height: 12),
                _newsletterSection(context, ref, l10n, palette),
                const SizedBox(height: 24),
                _linkSection(
                  context,
                  ref,
                  palette,
                  key: patreonSectionKey,
                  provider: AuthNotifier.patreon,
                  title: l10n.patreonSettingTitle,
                  body: l10n.patreonSettingBody,
                  linkedText: l10n.patreonLinked,
                  linkText: l10n.patreonLink,
                ),
                const SizedBox(height: 24),
                _linkSection(
                  context,
                  ref,
                  palette,
                  provider: OAuthProvider.github,
                  title: l10n.githubSettingTitle,
                  body: l10n.githubSettingBody,
                  linkedText: l10n.githubLinked,
                  linkText: l10n.githubLink,
                ),
                const SizedBox(height: 24),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.delete_forever, size: 18),
                    label: Text(l10n.deleteAccount),
                    onPressed: () => confirmAndDeleteAccount(context, ref),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: palette.dangerBtnBg,
                      side: BorderSide(color: palette.dangerBtnBg),
                    ),
                  ),
                ),
              ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Patreon / GitHub account link for the badge automations.
  Widget _linkSection(
    BuildContext context,
    WidgetRef ref,
    DmToolColors palette, {
    Key? key,
    required OAuthProvider provider,
    required String title,
    required String body,
    required String linkedText,
    required String linkText,
  }) {
    final l10n = L10n.of(context)!;
    final auth = ref.read(authProvider.notifier);
    final linked = auth.linkedIdentity(provider) != null;
    Future<void> run(Future<String?> Function() action) async {
      final err = await action();
      ref.invalidate(supporterTiersProvider);
      if (!context.mounted) return;
      setState(() {});
      if (err != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(l10n.hubErrorGeneric(err))));
      }
    }

    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title),
          subtitle: Text(body),
        ),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (linked)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.check_circle, size: 18, color: palette.successBtnBg),
                const SizedBox(width: 6),
                Text(linkedText),
              ]),
            if (linked)
              OutlinedButton(
                onPressed: () => run(() => auth.unlinkProvider(provider)),
                child: Text(l10n.patreonUnlink),
              )
            else
              FilledButton(
                onPressed: () => run(() => auth.signInWithOAuth(provider, link: true)),
                child: Text(linkText),
              ),
          ],
        ),
      ],
    );
  }

  Widget _newsletterSection(BuildContext context, WidgetRef ref, L10n l10n, DmToolColors palette) {
    final status = ref.watch(myNewsletterProvider);
    final subscribed = status.value ?? false;
    final onPressed = status.isLoading
        ? null
        : () async {
            try {
              await ref.read(adminUsersDataSourceProvider).setMyNewsletter(!subscribed);
            } catch (e) {
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(l10n.hubErrorGeneric('$e'))));
              }
            }
            ref.invalidate(myNewsletterProvider);
          };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.newsletterSettingTitle),
          subtitle: Text(l10n.newsletterSettingBody),
        ),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (subscribed)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.check_circle, size: 18, color: palette.successBtnBg),
                const SizedBox(width: 6),
                Text(l10n.newsletterSubscribed),
              ]),
            if (subscribed)
              OutlinedButton(onPressed: onPressed, child: Text(l10n.newsletterUnsubscribe))
            else
              FilledButton(onPressed: onPressed, child: Text(l10n.newsletterSubscribe)),
          ],
        ),
      ],
    );
  }

  void _restoreTrashItem(BuildContext context, WidgetRef ref, TrashItem item, DmToolColors palette) {
    final l10n = L10n.of(context)!;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.trashRestoreTitle(item.type)),
        content: Text(l10n.trashRestoreBody(item.originalName)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.btnCancel)),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              switch (item.kind) {
                case 'package':
                  await ref
                      .read(packageRepositoryProvider)
                      .restoreFromTrash(item.id);
                  ref.invalidate(trashListProvider);
                  ref.invalidate(packageListProvider);
                case 'character':
                  await ref
                      .read(characterListProvider.notifier)
                      .restoreFromTrash(item.id);
                  ref.invalidate(trashListProvider);
                default:
                  await ref
                      .read(campaignRepositoryProvider)
                      .restoreFromTrash(item.id);
                  ref.invalidate(trashListProvider);
                  ref.invalidate(campaignInfoListProvider);
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l10n.trashRestoreSuccess(item.originalName))),
                );
              }
            },
            style: FilledButton.styleFrom(backgroundColor: palette.successBtnBg, foregroundColor: palette.successBtnText),
            child: Text(l10n.btnRestore),
          ),
        ],
      ),
    );
  }

  void _emptyTrash(BuildContext context, WidgetRef ref, List<TrashItem> items, DmToolColors palette) {
    final l10n = L10n.of(context)!;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.trashEmptyAllTitle),
        content: Text(l10n.trashEmptyAllBody(items.length)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.btnCancel)),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final messenger = ScaffoldMessenger.of(context);
              for (final item in items) {
                switch (item.kind) {
                  case 'package':
                    await ref
                        .read(packageRepositoryProvider)
                        .permanentlyDelete(item.id);
                  case 'character':
                    await ref
                        .read(characterRepositoryProvider)
                        .permanentlyDelete(item.id);
                  default:
                    await ref
                        .read(campaignRepositoryProvider)
                        .permanentlyDelete(item.id);
                }
              }
              ref.invalidate(trashListProvider);
              messenger.showSnackBar(
                SnackBar(content: Text(l10n.trashEmptyAllSuccess(items.length))),
              );
            },
            style: FilledButton.styleFrom(backgroundColor: palette.dangerBtnBg, foregroundColor: palette.dangerBtnText),
            child: Text(l10n.btnDelete),
          ),
        ],
      ),
    );
  }

  void _permanentlyDeleteTrashItem(BuildContext context, WidgetRef ref, TrashItem item, DmToolColors palette) {
    final l10n = L10n.of(context)!;
    final typeLabel = item.type.toLowerCase();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.trashDeleteTitle),
        content: Text(l10n.trashDeleteBody(typeLabel, item.originalName)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.btnCancel)),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              switch (item.kind) {
                case 'package':
                  await ref
                      .read(packageRepositoryProvider)
                      .permanentlyDelete(item.id);
                case 'character':
                  await ref
                      .read(characterRepositoryProvider)
                      .permanentlyDelete(item.id);
                default:
                  await ref
                      .read(campaignRepositoryProvider)
                      .permanentlyDelete(item.id);
              }
              ref.invalidate(trashListProvider);
            },
            style: FilledButton.styleFrom(backgroundColor: palette.dangerBtnBg, foregroundColor: palette.dangerBtnText),
            child: Text(l10n.btnDelete),
          ),
        ],
      ),
    );
  }

  Widget _pathRow(String label, String path, DmToolColors palette) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(width: 80, child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: palette.tabText))),
          Expanded(child: Text(path, style: TextStyle(fontSize: 11, color: palette.sidebarLabelSecondary), overflow: TextOverflow.ellipsis)),
        ],
      ),
    );
  }

  Widget _diceLookList(String title, List<String> names, String selected, String appTheme, DmToolColors palette, L10n l10n, bool phone) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: palette.sidebarLabelSecondary)),
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: phone ? 3 : 6,
            childAspectRatio: 1.5,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
          ),
          itemCount: names.length,
          itemBuilder: (context, i) {
            // Each card in its own dice look: the body colour, the ink and font for a "20".
            final name = names[i];
            final look = diceLooks[resolveDiceLook(name, appTheme)]!;
            final isSelected = name == selected;
            return InkWell(
              borderRadius: palette.br,
              onTap: () => ref.read(uiStateProvider.notifier).update((s) => s.copyWith(diceTheme: name)),
              child: Container(
                decoration: BoxDecoration(
                  color: look.body,
                  borderRadius: palette.br,
                  border: Border.all(
                    color: isSelected ? look.ink : palette.featureCardBorder,
                    width: isSelected ? 2 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('20', style: diceFont(look).copyWith(color: look.ink, fontSize: 20, height: 1)),
                    const SizedBox(height: 4),
                    Text(
                      name == 'auto' ? l10n.diceThemeAuto : name[0].toUpperCase() + name.substring(1),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        color: look.ink,
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _dot(Color color) {
    return Container(
      width: 10,
      height: 10,
      margin: const EdgeInsets.symmetric(horizontal: 2),
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// Copy path + open-in-file-manager helper. Open button is desktop-only.
class _DataPathActions extends StatelessWidget {
  final String path;
  final DmToolColors palette;
  const _DataPathActions({required this.path, required this.palette});

  bool get _canOpen =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  Future<void> _open(BuildContext context) async {
    try {
      final String exe;
      final List<String> args;
      if (Platform.isWindows) {
        exe = 'explorer';
        args = [path];
      } else if (Platform.isMacOS) {
        exe = 'open';
        args = [path];
      } else {
        exe = 'xdg-open';
        args = [path];
      }
      await Process.start(exe, args, mode: ProcessStartMode.detached);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(L10n.of(context)!.openFolderFailed('$e'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: path));
            if (context.mounted) {
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(L10n.of(context)!.pathCopied)));
            }
          },
          icon: const Icon(Icons.copy, size: 14),
          label: Text(L10n.of(context)!.copyPath,
              style: const TextStyle(fontSize: 12)),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            minimumSize: const Size(0, 28),
          ),
        ),
        if (_canOpen) ...[
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: () => _open(context),
            icon: const Icon(Icons.folder_open, size: 14),
            label: Text(L10n.of(context)!.openDataFolder,
                style: const TextStyle(fontSize: 12)),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: const Size(0, 28),
            ),
          ),
        ],
      ],
    );
  }
}

// =============================================================================
// Sound Library Section
// =============================================================================

class _SoundLibrarySection extends ConsumerWidget {
  final DmToolColors palette;
  const _SoundLibrarySection({required this.palette});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final themesAsync = ref.watch(soundpadThemesProvider);
    final libraryAsync = ref.watch(soundpadLibraryProvider);
    final totalSizeAsync = ref.watch(soundpadTotalSizeProvider);
    final notifier = ref.read(soundpadStateProvider.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.settingsSoundLibrary, style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: palette.tabActiveText)),
        const SizedBox(height: 4),
        Text(
          l10n.soundpadRootLabel(AppPaths.soundpadRoot),
          style: TextStyle(fontSize: 10, color: palette.sidebarLabelSecondary),
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Text(
          totalSizeAsync.when(
            data: (bytes) => l10n.soundpadTotalSize(
                (bytes / (1024 * 1024)).toStringAsFixed(1)),
            loading: () => l10n.soundpadTotalSize('—'),
            error: (_, _) => l10n.soundpadTotalSize('?'),
          ),
          style: TextStyle(fontSize: 10, color: palette.sidebarLabelSecondary),
        ),

        const SizedBox(height: 16),

        // --- THEMES ---
        _sectionHeader(l10n.soundpadThemes, Icons.music_note, palette),
        const SizedBox(height: 8),
        themesAsync.when(
          data: (themes) => Column(
            children: [
              if (themes.isEmpty)
                _emptyHint(l10n.soundpadNoThemes, palette),
              ...themes.entries.map((e) => _ThemeCard(
                    theme: e.value,
                    palette: palette,
                    onDelete: () => _deleteTheme(context, ref, notifier, e.value),
                  )),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _createTheme(context, ref, notifier),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(l10n.soundpadCreateTheme),
                ),
              ),
            ],
          ),
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text(L10n.of(context)!.hubErrorGeneric('$e')),
        ),

        const SizedBox(height: 20),

        // --- AMBIENCE ---
        _sectionHeader(l10n.soundpadTabAmbience, Icons.water, palette),
        const SizedBox(height: 8),
        libraryAsync.when(
          data: (library) => Column(
            children: [
              if (library.ambience.isEmpty)
                _emptyHint(l10n.soundpadNoAmbience, palette),
              ...library.ambience.map((a) => _SoundRow(
                    name: a.name,
                    id: a.id,
                    fileCount: a.files.length,
                    palette: palette,
                    onDelete: () => _deleteSound(context, ref, notifier, 'ambience', a.id, a.name),
                  )),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _addSound(context, ref, notifier, 'ambience'),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(l10n.soundpadAddAmbience),
                ),
              ),
            ],
          ),
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text(L10n.of(context)!.hubErrorGeneric('$e')),
        ),

        const SizedBox(height: 20),

        // --- SFX ---
        _sectionHeader(l10n.soundpadTabSfx, Icons.volume_up, palette),
        const SizedBox(height: 8),
        libraryAsync.when(
          data: (library) => Column(
            children: [
              if (library.sfx.isEmpty)
                _emptyHint(l10n.soundpadNoSfx, palette),
              ...library.sfx.map((s) => _SoundRow(
                    name: s.name,
                    id: s.id,
                    fileCount: s.files.length,
                    palette: palette,
                    onDelete: () => _deleteSound(context, ref, notifier, 'sfx', s.id, s.name),
                  )),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _addSound(context, ref, notifier, 'sfx'),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(l10n.soundpadAddSfx),
                ),
              ),
            ],
          ),
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => Text(L10n.of(context)!.hubErrorGeneric('$e')),
        ),
      ],
    );
  }

  Widget _sectionHeader(String title, IconData icon, DmToolColors palette) {
    return Row(
      children: [
        Icon(icon, size: 16, color: palette.featureCardAccent),
        const SizedBox(width: 6),
        Text(title, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: palette.tabActiveText)),
      ],
    );
  }

  Widget _emptyHint(String text, DmToolColors palette) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(text, style: TextStyle(fontSize: 12, color: palette.sidebarLabelSecondary)),
    );
  }

  Future<void> _createTheme(BuildContext context, WidgetRef ref, SoundpadNotifier notifier) async {
    final l10n = L10n.of(context)!;
    final result = await ThemeBuilderDialog.show(context, palette);
    if (result == null) return;

    final createResult = await notifier.createTheme(result.name, result.id, result.stateMap);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(createResult.$1 ? l10n.soundpadThemeCreated(result.name) : createResult.$2)),
      );
    }
  }

  Future<void> _deleteTheme(BuildContext context, WidgetRef ref, SoundpadNotifier notifier, SoundpadTheme theme) async {
    final l10n = L10n.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.soundpadDeleteThemeTitle),
        content: Text(l10n.soundpadDeleteThemeBody(theme.name)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.btnCancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: palette.dangerBtnBg, foregroundColor: palette.dangerBtnText),
            child: Text(l10n.btnDelete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final result = await notifier.deleteTheme(theme.id);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.$1 ? l10n.soundpadThemeDeleted : result.$2)),
      );
    }
  }

  Future<void> _addSound(BuildContext context, WidgetRef ref, SoundpadNotifier notifier, String category) async {
    final l10n = L10n.of(context)!;
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['wav', 'mp3', 'ogg', 'flac', 'm4a'],
      allowMultiple: true,
    );
    if (result == null || result.files.isEmpty) return;
    if (!context.mounted) return;

    // Tek dosya ise isim sor, çoklu ise dosya adlarını kullan
    if (result.files.length == 1) {
      final controller = TextEditingController();
      final name = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.soundpadAddSoundDialogTitle),
          content: TextField(controller: controller, autofocus: true),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.btnCancel)),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: Text(l10n.btnAdd),
            ),
          ],
        ),
      ).whenComplete(controller.dispose);
      if (name == null || name.isEmpty) return;
      final addResult = await notifier.addSound(category, name, result.files.first.path!);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(addResult.$1 ? l10n.soundpadSoundAdded : addResult.$2)),
        );
      }
    } else {
      var added = 0;
      for (final file in result.files) {
        if (file.path == null) continue;
        final name = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
        final r = await notifier.addSound(category, name, file.path!);
        if (r.$1) added++;
      }
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.soundpadSoundsAdded(added))),
        );
      }
    }
  }

  Future<void> _deleteSound(
    BuildContext context,
    WidgetRef ref,
    SoundpadNotifier notifier,
    String category,
    String soundId,
    String soundName,
  ) async {
    final l10n = L10n.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.soundpadRemoveSoundTitle),
        content: Text(l10n.soundpadRemoveSoundBody(soundName)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.btnCancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: palette.dangerBtnBg, foregroundColor: palette.dangerBtnText),
            child: Text(l10n.btnRemove),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final result = await notifier.removeSound(category, soundId);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.$1 ? l10n.soundpadSoundRemoved : result.$2)),
      );
    }
  }
}

// =============================================================================
// Theme Card (settings)
// =============================================================================

class _ThemeCard extends StatelessWidget {
  final SoundpadTheme theme;
  final DmToolColors palette;
  final VoidCallback onDelete;

  const _ThemeCard({required this.theme, required this.palette, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        borderRadius: palette.br,
        border: Border.all(color: palette.featureCardBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.music_note, size: 16, color: palette.featureCardAccent),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(theme.name, style: TextStyle(fontSize: 13, color: palette.tabActiveText)),
                Text(
                  l10n.soundpadStatesCount(theme.states.length, theme.states.keys.join(", ")),
                  style: TextStyle(fontSize: 10, color: palette.sidebarLabelSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(Icons.delete_outline, size: 18, color: palette.dangerBtnBg),
            tooltip: l10n.soundpadDeleteThemeTitle,
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}

// =============================================================================
// Sound Row (ambience / sfx item in settings)
// =============================================================================

class _SoundRow extends StatelessWidget {
  final String name;
  final String id;
  final int fileCount;
  final DmToolColors palette;
  final VoidCallback onDelete;

  const _SoundRow({
    required this.name,
    required this.id,
    required this.fileCount,
    required this.palette,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = L10n.of(context)!;
    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        borderRadius: palette.br,
        border: Border.all(color: palette.featureCardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(name, style: TextStyle(fontSize: 13, color: palette.tabActiveText)),
          ),
          Text(
            l10n.soundpadFilesCount(fileCount),
            style: TextStyle(fontSize: 10, color: palette.sidebarLabelSecondary),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: Icon(Icons.delete_outline, size: 16, color: palette.dangerBtnBg),
            tooltip: l10n.btnRemove,
            constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
            padding: EdgeInsets.zero,
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
