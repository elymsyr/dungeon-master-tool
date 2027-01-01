import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../application/providers/follows_provider.dart';
import '../../../domain/entities/user_profile.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../profile_avatar.dart';
import '../supporter_badge.dart';
import 'kit.dart';

/// Someone in a list: tap opens the profile, the button follows.
class StyledPerson extends StatelessWidget {
  const StyledPerson(this.profile, {super.key, this.trailing, this.onTap});
  final UserProfile profile;

  /// Replaces the follow button.
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final bio = profile.bio?.trim() ?? '';
    return DecoratedBox(
      decoration: BoxDecoration(
        border: p.isBook
            ? Border(bottom: BorderSide(color: p.sidebarDivider))
            : null,
      ),
      child: InkWell(
        borderRadius: p.r(10),
        onTap: onTap ?? () => context.push('/profile/${profile.userId}'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            children: [
              ProfileAvatar(
                avatarUrl: profile.avatarUrl,
                fallbackText: profile.username,
                size: 46,
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BadgedName(
                      profile.displayName ?? profile.username,
                      userId: profile.userId,
                      style: TextStyle(
                        fontFamily: p.headingFont,
                        fontSize: p.isBook ? 19 : 15,
                        height: 1.2,
                        fontWeight: FontWeight.bold,
                        color: p.tabActiveText,
                      ),
                    ),
                    StyledCaption(
                      bio.isEmpty ? '@${profile.username}' : bio,
                      maxLines: 2,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              trailing ?? FollowButton(profile.userId),
            ],
          ),
        ),
      ),
    );
  }
}

class FollowButton extends ConsumerWidget {
  const FollowButton(this.userId, {super.key, this.height = 40});
  final String userId;
  final double height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = L10n.of(context)!;
    final following =
        ref.watch(followOverrideProvider(userId)) ??
        ref.watch(isFollowingProvider(userId)).valueOrNull ??
        false;
    void toggle() => ref.read(followToggleProvider.notifier).toggle(userId);
    return following
        ? StyledSoftButton(
            icon: Icons.check,
            label: l10n.btnUnfollow,
            height: height,
            onTap: toggle,
          )
        : StyledBigButton(
            icon: Icons.add,
            label: l10n.btnFollow,
            height: height,
            expand: false,
            onTap: toggle,
          );
  }
}
