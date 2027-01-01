import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show OAuthProvider;

import '../../../application/providers/moderation_provider.dart';
import '../../widgets/moderation_menu.dart';
import '../../../application/providers/admin_provider.dart';
import '../../../application/providers/auth_provider.dart';
import '../../../application/providers/profile_provider.dart';
import '../../../application/providers/supporter_badges_provider.dart';
import '../../../data/datasources/remote/supporter_badges_remote_ds.dart';
import '../../dialogs/delete_account_dialog.dart';
import '../../dialogs/profile_edit_dialog.dart';
import '../../dialogs/support_dialog.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/supporter_badge.dart';

/// Hesaba bağlı ayarlar: profil, bülten, bağlı hesaplar, rozetler, hesap silme.
/// Profil menüsünden (sağ üst) açılır; uygulama ayarları Settings sekmesinde kalır.
class ProfileSettingsScreen extends ConsumerStatefulWidget {
  const ProfileSettingsScreen({super.key, this.scrollToConnections = false});

  static const path = '/profile/settings';

  /// Support dialog'undaki "uygulamada bağla" butonu: Bağlantılar'a kaydır.
  final bool scrollToConnections;

  /// Pushes the screen; a no-op when it is already on top (e.g. Support
  /// dialog opened from its own badges link).
  static void open(BuildContext context, {bool connections = false}) {
    final router = GoRouter.of(context);
    if (router.state.matchedLocation == path) return;
    router.push(connections ? '$path?section=connections' : path);
  }

  @override
  ConsumerState<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends ConsumerState<ProfileSettingsScreen> {
  final _connectionsKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.scrollToConnections) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _connectionsKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300));
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    final signedIn = ref.watch(authProvider) != null;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.profileMenuProfileSettings)),
      body: !signedIn
          ? const SizedBox.shrink()
          : SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _profileSection(context, l10n, palette),
                      const SizedBox(height: 24),
                      _connectionsSection(context, ref, l10n, palette),
                      const SizedBox(height: 24),
                      _badgesSection(context, ref, l10n),
                      const SizedBox(height: 24),
                      _newsletterSection(context, ref, l10n, palette),
                      const SizedBox(height: 24),
                      _blockedSection(context, ref, l10n, palette),
                      // Danger zone: en altta, kazara dokunuşun en uzak olduğu yer.
                      const SizedBox(height: 40),
                      const Divider(),
                      const SizedBox(height: 12),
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
                  ),
                ),
              ),
            ),
    );
  }

  Widget _profileSection(BuildContext context, L10n l10n, DmToolColors palette) {
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final auth = ref.watch(authProvider)!;
    final username = profile?.username ?? auth.email.split('@').first;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: ProfileAvatar(avatarUrl: profile?.avatarUrl, fallbackText: username, size: 48),
      title: Text(profile?.displayName ?? username),
      subtitle: Text('@$username'),
      trailing: FilledButton.icon(
        icon: const Icon(Icons.edit, size: 18),
        label: Text(profile == null ? l10n.profileCreate : l10n.profileMenuEditProfile),
        onPressed: () => ProfileEditDialog.show(context, existing: profile),
      ),
      onTap: () => context.push('/profile/me'),
    );
  }

  /// Linked sign-in accounts. The sign-up account is fixed; the others can be
  /// linked and unlinked. GitHub and Patreon feed the badge automations.
  Widget _connectionsSection(BuildContext context, WidgetRef ref, L10n l10n, DmToolColors palette) {
    final auth = ref.read(authProvider.notifier);
    final signup = ref.watch(authProvider)?.provider;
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

    Widget row(OAuthProvider provider, IconData icon, String name, String? body) {
      final linked = auth.linkedIdentity(provider) != null;
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon, color: linked ? palette.successBtnBg : palette.sidebarLabelSecondary),
        title: Text(name),
        subtitle: body == null ? null : Text(body),
        trailing: provider.name == signup
            ? Chip(
                avatar: const Icon(Icons.lock, size: 16),
                label: Text(l10n.connectionSignup),
              )
            : linked
                ? OutlinedButton(
                    onPressed: () => run(() => auth.unlinkProvider(provider)),
                    child: Text(l10n.patreonUnlink),
                  )
                : FilledButton(
                    onPressed: () => run(() => auth.signInWithOAuth(provider, link: true)),
                    child: Text(l10n.connectionLink),
                  ),
      );
    }

    return Column(
      key: _connectionsKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.connectionsTitle),
          subtitle: Text(l10n.connectionsBody),
        ),
        row(OAuthProvider.google, Icons.g_mobiledata, 'Google', null),
        row(OAuthProvider.github, Icons.code, l10n.githubSettingTitle, l10n.githubSettingBody),
        row(AuthNotifier.patreon, Icons.favorite, l10n.patreonSettingTitle, l10n.patreonSettingBody),
      ],
    );
  }

  /// The user's own badges; the selected ones are shown next to their name.
  Widget _badgesSection(BuildContext context, WidgetRef ref, L10n l10n) {
    final uid = ref.watch(authProvider)?.uid;
    final badges = ref.watch(
      supporterTiersProvider.select((a) => a.valueOrNull?[uid] ?? const <HeldBadge>[]),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.badgesTitle),
          subtitle: Text(badges.isEmpty ? l10n.badgesEmpty : l10n.badgesBody),
        ),
        InkWell(
          onTap: () => SupportDialog.show(context),
          child: Text(
            l10n.badgesEarnLink,
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              decoration: TextDecoration.underline,
              decorationColor: Theme.of(context).colorScheme.primary,
              fontSize: 12,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final b in badges)
              FilterChip(
                showCheckmark: false,
                selected: b.shown,
                avatar: Opacity(
                  opacity: b.shown ? 1 : 0.4,
                  child: Image.asset(supporterTierAsset(b.tier), filterQuality: FilterQuality.medium),
                ),
                label: Text(supporterTierLabel(l10n, b.tier)),
                onSelected: (shown) async {
                  try {
                    await ref.read(supporterBadgesDataSourceProvider).setMyBadgeShown(b.tier, shown);
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(l10n.hubErrorGeneric('$e'))));
                    }
                  }
                  ref.invalidate(supporterTiersProvider);
                },
              ),
          ],
        ),
      ],
    );
  }

  /// Engellenenler: gönderileri ve ilanları gizli olduğu için engel kaldırma
  /// yolu burada durur.
  Widget _blockedSection(BuildContext context, WidgetRef ref, L10n l10n, DmToolColors palette) {
    final blocked = ref.watch(blockedUsersProvider).valueOrNull ?? const <String, String>{};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.modBlockedUsers),
          subtitle: blocked.isEmpty ? Text(l10n.modBlockedNone) : null,
        ),
        for (final e in blocked.entries)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.block, size: 20),
            title: Text('@${e.value}'),
            onTap: () => context.push('/profile/${e.key}'),
            trailing: OutlinedButton(
              onPressed: () => toggleUserBlock(context, ref, userId: e.key, username: e.value),
              child: Text(l10n.modUnblock),
            ),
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
            ref.invalidate(supporterTiersProvider); // Haberci rozeti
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
}
