import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../application/providers/auth_provider.dart';
import '../../../application/providers/campaign_provider.dart';
import '../../../application/providers/character_provider.dart';
import '../../../application/providers/hub_tab_provider.dart';
import '../../../application/providers/package_provider.dart';
import '../../../application/providers/social_providers.dart';
import '../../../application/providers/profile_provider.dart';
import '../../../application/providers/ui_state_provider.dart';
import '../../../application/providers/user_session_provider.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/utils/screen_type.dart';
import '../../dialogs/bug_report_dialog.dart';
import '../../dialogs/profile_edit_dialog.dart';
import '../../dialogs/welcome_dialog.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/style_nav.dart';
import '../../widgets/styled/kit.dart';
import '../../widgets/styled/nav.dart';
import '../../widgets/app_icon_image.dart';
import '../../widgets/help_icon_button.dart';
import '../../widgets/notification_icon_button.dart';
import '../../widgets/lazy_indexed_stack.dart';
import '../../widgets/profile_menu_button.dart';
import '../../widgets/version_indicator_button.dart';
import 'characters_tab.dart';
import 'packages_tab.dart';
import 'settings_tab.dart';
import 'social_tab.dart';
import 'templates_tab.dart';
import 'worlds_tab.dart';

class HubScreen extends ConsumerStatefulWidget {
  const HubScreen({super.key});

  @override
  ConsumerState<HubScreen> createState() => _HubScreenState();
}

class _HubScreenState extends ConsumerState<HubScreen> {
  bool _profileDialogOpen = false;

  static const _settingsTabIndex = settingsTabIndex;

  @override
  void initState() {
    super.initState();
    // Manuel sync modeli: hub mount'ta otomatik cloud catch-up YOK. World
    // exit → hub re-mount fullscreen "Syncing from cloud..." splash'ı buradan
    // geliyordu. Sync artık sadece SaveSyncIndicator "Sync" butonuyla
    // tetiklenir.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      // Hub list provider'larını ilk frame'den SONRA warm-load et — eager
      // build() içinde watch etmek cold start'ta 3 ağır query'i mount frame'ine
      // yığıyordu. Tab'a tıklandığında zaten LazyIndexedStack içinden
      // watch'lanıyor; bu tetikleme sadece spinner ihtimalini düşürür.
      ref.read(campaignInfoListProvider);
      ref.read(characterListProvider);
      ref.read(packageListProvider);

      final ui = ref.read(uiStateProvider);
      if (ui.welcomeSeen) return;
      await WelcomeDialog.show(context);
      if (!mounted) return;
      ref
          .read(uiStateProvider.notifier)
          .update((s) => s.copyWith(welcomeSeen: true));
    });
  }

  static const _tabIcons = <IconData>[
    Icons.people,
    Icons.settings,
    Icons.public,
    Icons.person,
    Icons.description,
    Icons.inventory_2,
  ];

  List<({IconData icon, String label})> _buildTabs(L10n l10n) => [
        (icon: _tabIcons[0], label: l10n.tabSocial),
        (icon: _tabIcons[1], label: l10n.tabSettings),
        (icon: _tabIcons[2], label: l10n.tabWorlds),
        (icon: _tabIcons[3], label: l10n.tabCharacters),
        (icon: _tabIcons[4], label: l10n.tabTemplates),
        (icon: _tabIcons[5], label: l10n.tabPackages),
      ];

  /// Renders [icon], optionally layered with a small accent dot in the top-
  /// right when [showBadge] is true. Shared by every navigation surface
  /// (side rail, bottom nav, landscape sheet) so the multi-device hint is
  /// consistent wherever the Settings icon appears.
  Widget _tabIcon({
    required IconData icon,
    required Color color,
    required bool showBadge,
    required Color badgeColor,
    double size = 22,
  }) {
    final iconWidget = Icon(icon, size: size, color: color);
    if (!showBadge) return iconWidget;
    return SizedBox(
      width: size + 6,
      height: size + 6,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: 0,
            top: 3,
            child: iconWidget,
          ),
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 1),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // IndexedStack ile state korunur — tab değişince widget'lar yeniden oluşturulmaz
  final _tabContent = const [
    SocialTab(),
    SettingsTab(),
    WorldsTab(),
    CharactersTab(),
    TemplatesTab(),
    PackagesTab(),
  ];

  void _showLandscapeNavSheet(
    DmToolColors palette, {
    bool hasUnread = false,
    required int currentTabIndex,
    required List<int> visibleTabs,
  }) {
    showModalBottomSheet(
      context: context,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: context.dmRadius(12).topLeft),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Wrap(
            alignment: WrapAlignment.center,
            children: [
              for (final i in visibleTabs)
                _buildLandscapeSheetTile(
                  ctx: ctx,
                  index: i,
                  palette: palette,
                  hasUnread: hasUnread,
                  currentTabIndex: currentTabIndex,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLandscapeSheetTile({
    required BuildContext ctx,
    required int index,
    required DmToolColors palette,
    required bool hasUnread,
    required int currentTabIndex,
  }) {
    final t = _buildTabs(L10n.of(ctx)!)[index];
    final isActive = index == currentTabIndex;
    return InkWell(
      onTap: () {
        Navigator.pop(ctx);
        ref.read(hubTabIndexProvider.notifier).state = index;
      },
      child: SizedBox(
        width: 80,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _tabIcon(
                icon: t.icon,
                size: 24,
                color: isActive ? palette.tabIndicator : palette.tabText,
                showBadge: index == 0 && hasUnread,
                badgeColor: palette.featureCardAccent,
              ),
              const SizedBox(height: 4),
              Text(t.label,
                style: TextStyle(
                  fontSize: 11,
                  color: isActive ? palette.tabIndicator : palette.tabText,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Help wiki page (see help_wiki_dialog.dart) for the visible tab.
  String _helpPageForTab(int index, String socialSubTab) => switch (index) {
        0 => switch (socialSubTab) {
            'marketplace' => 'marketplace',
            'messages' => 'messages',
            'gameListings' => 'game-listings',
            _ => 'feed',
          },
        1 => 'settings',
        2 => 'worlds',
        3 => 'characters',
        4 => 'templates',
        _ => 'packages',
      };

  @override
  Widget build(BuildContext context) {
    // Manuel sync modeli: personal realtime kanalı otomatik açılmaz. Sync
    // butonu çağrıldığında subscribe + bootstrap yapılır.

    // Eager warm-load initState postFrame'e taşındı (cold start frame
    // budget'ını korumak için). Build içinde watch yok.

    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    final socialSubTab = ref.watch(socialSubTabProvider);
    final tabIndex = ref.watch(hubTabIndexProvider);
    final helpPage = _helpPageForTab(tabIndex, socialSubTab);
    final screen = getScreenType(context);
    final isLandscapePhone = screen == ScreenType.phone &&
        MediaQuery.orientationOf(context) == Orientation.landscape;
    // Settings is accessible only via the profile menu — hidden on desktop
    // side rail, mobile bottom nav, and landscape sheet.
    final tabs = _buildTabs(l10n);
    final visibleTabs = <int>[
      for (var i = 0; i < tabs.length; i++)
        if (i != _settingsTabIndex) i,
    ];
    // Unread messages — badge on Social tab. H1: select the boolean
    // outcome so loading/error transitions of the FutureProvider don't
    // re-render the entire hub frame; only flipping unread→read does.
    final hasUnread = ref.watch(
      totalNotificationCountProvider.select((a) => (a.valueOrNull ?? 0) > 0),
    );

    // Redirect to landing on sign-out when Supabase is configured.
    ref.listen(authProvider, (prev, next) async {
      if (prev != null && next == null && SupabaseConfig.isConfigured) {
        await ref.read(userSessionProvider.notifier).deactivate();
        if (context.mounted) context.go('/');
      }
    });

    // Yeni sign-in olan kullanıcı profile yoksa username seçim dialog'u zorla aç.
    // Flag yalnızca sign-out'ta resetlenir; dialog kapanınca resetlenmez —
    // aksi halde invalidate sonrası yarış (refetch null döner) dialog'u
    // ikinci kez açabiliyor.
    ref.listen(currentProfileProvider, (prev, next) {
      next.whenData((profile) {
        if (profile != null) return;
        if (!SupabaseConfig.isConfigured) return;
        if (ref.read(authProvider) == null) return;
        if (_profileDialogOpen) return;
        _profileDialogOpen = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!context.mounted) return;
          ProfileEditDialog.show(context);
        });
      });
    });
    // Sign-out sonrası flag'i temizle (yeni kullanıcı için tekrar açılabilsin).
    ref.listen(authProvider, (prev, next) {
      if (next == null) _profileDialogOpen = false;
    });

    if (palette.isStyled) {
      return PopScope(
        canPop: false,
        child: _styledScaffold(
          palette,
          l10n,
          tabs: tabs,
          visibleTabs: visibleTabs,
          tabIndex: tabIndex,
          helpPage: helpPage,
          hasUnread: hasUnread,
          screen: screen,
          landscapePhone: isLandscapePhone,
        ),
      );
    }

    return PopScope(
      canPop: false,
      child: Scaffold(
      appBar: AppBar(
        leading: isLandscapePhone
            ? IconButton(
                icon: const Icon(Icons.menu, size: 22),
                onPressed: () => _showLandscapeNavSheet(
                  palette,
                  hasUnread: hasUnread,
                  currentTabIndex: tabIndex,
                  visibleTabs: visibleTabs,
                ),
              )
            : null,
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            const AppIconImage(size: 30),
            const SizedBox(width: 8),
            Expanded(
              // Shrinks on narrow phones rather than losing its last letter.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(l10n.appTitle,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
        actions: [
          const VersionIndicatorButton(),
          const NotificationIconButton(),
          HelpIconButton(page: helpPage),
          // Bug report duplicates the entry inside the profile menu — keep
          // the desktop/tablet shortcut, hide on phone where space is tight.
          if (screen != ScreenType.phone)
            IconButton(
              tooltip: l10n.hubReportBugTooltip,
              icon: const Icon(Icons.bug_report_outlined),
              onPressed: () => BugReportDialog.show(context),
            ),
          // Profile menu — avatar + username with popup actions
          const ProfileMenuButton(),
          const SizedBox(width: 4),
        ],
      ),
      body: RepaintBoundary(
        child: switch (screen) {
          // Desktop/Tablet: sol rail + sağ content
          ScreenType.desktop || ScreenType.tablet => Row(
              children: [
                _HubSideRail(
                  tabs: tabs,
                  visibleTabs: visibleTabs,
                  selectedIndex: tabIndex,
                  onSelected: (i) =>
                      ref.read(hubTabIndexProvider.notifier).state = i,
                  palette: palette,
                  settingsTabIndex: _settingsTabIndex,
                  socialBadge: hasUnread,
                ),
                VerticalDivider(width: 1, color: palette.sidebarDivider),
                Expanded(
                  child: LazyIndexedStack(
                    index: tabIndex,
                    children: _tabContent,
                  ),
                ),
              ],
            ),
          // Mobile: portrait=BottomNav, landscape=leading burger menu
          ScreenType.phone => LazyIndexedStack(
            index: tabIndex,
            children: _tabContent,
          ),
        },
      ),
      bottomNavigationBar: (screen == ScreenType.phone && !isLandscapePhone)
          ? _MobileHubNavBar(
              tabs: tabs,
              visibleTabs: visibleTabs,
              selectedTabIndex: tabIndex,
              onSelected: (i) =>
                  ref.read(hubTabIndexProvider.notifier).state = i,
              palette: palette,
              settingsTabIndex: _settingsTabIndex,
              socialBadge: hasUnread,
            )
          : null,
    ),
    );
  }

  /// Rulebook and Gallery: no app bar. The Rulebook carries its navigation on
  /// the binding (foot on a phone, spine on wide screens); in the Gallery the
  /// page runs under a glass top row and, on a phone, a floating bar.
  Widget _styledScaffold(
    DmToolColors palette,
    L10n l10n, {
    required List<({IconData icon, String label})> tabs,
    required List<int> visibleTabs,
    required int tabIndex,
    required String helpPage,
    required bool hasUnread,
    required ScreenType screen,
    required bool landscapePhone,
  }) {
    final phone = screen == ScreenType.phone;
    final book = palette.isBook;
    final entries = [
      for (final i in visibleTabs)
        NavEntry(tabs[i].icon, tabs[i].label, badge: i == 0 && hasUnread),
    ];
    final selected = visibleTabs.indexOf(tabIndex);
    void select(int i) =>
        ref.read(hubTabIndexProvider.notifier).state = visibleTabs[i];

    final tools = <Widget>[
      const VersionIndicatorButton(),
      const NotificationIconButton(),
      HelpIconButton(page: helpPage),
      if (!phone)
        IconButton(
          tooltip: l10n.hubReportBugTooltip,
          icon: const Icon(Icons.bug_report_outlined),
          onPressed: () => BugReportDialog.show(context),
        ),
      const ProfileMenuButton(),
    ];
    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (landscapePhone)
          IconButton(
            icon: const Icon(Icons.menu),
            onPressed: () => _showLandscapeNavSheet(
              palette,
              hasUnread: hasUnread,
              currentTabIndex: tabIndex,
              visibleTabs: visibleTabs,
            ),
          )
        else
          SizedBox(width: book ? 8 : 9),
        const AppIconImage(size: 28),
        const SizedBox(width: 9),
        // A phone in the Gallery shows the mark alone: the glass is small.
        if (book || !phone) ...[
          Flexible(
            child: Text(
              l10n.appTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: palette.headingFont,
                fontSize: book ? 18 : 15,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
      ],
    );

    // The four library tabs draw under the bars themselves; Social and
    // Settings stay between them.
    final content = RepaintBoundary(
      child: LazyIndexedStack(
        index: tabIndex,
        children: [
          for (final (i, tab) in _tabContent.indexed)
            i < 2 && !book ? SafeArea(child: tab) : tab,
        ],
      ),
    );

    if (book) {
      if (!phone) {
        return Scaffold(
          body: Row(
            children: [
              BookSpine(
                head: Row(
                  children: [
                    const AppIconImage(size: 30),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(l10n.appTitle, maxLines: 2),
                    ),
                  ],
                ),
                entries: entries,
                selected: selected,
                onSelect: select,
                foot: tools,
              ),
              Expanded(child: SafeArea(left: false, child: content)),
            ],
          ),
        );
      }
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              StyledTopBar(leading: brand, actions: tools),
              Expanded(child: content),
            ],
          ),
        ),
        bottomNavigationBar: landscapePhone
            ? null
            : StyledBottomNav(
                entries: entries,
                selected: selected,
                onSelect: select,
              ),
      );
    }

    return Scaffold(
      extendBody: true,
      body: Builder(
        builder: (context) {
          final mq = MediaQuery.of(context);
          return Stack(
            children: [
              MediaQuery(
                data: mq.copyWith(
                  padding: mq.padding.copyWith(
                    top: mq.padding.top + kStyledTopBar,
                  ),
                ),
                child: content,
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: StyledTopBar(
                    leading: brand,
                    center: phone
                        ? null
                        : GlassNav(
                            entries: entries,
                            selected: selected,
                            onSelect: select,
                          ),
                    actions: tools,
                  ),
                ),
              ),
            ],
          );
        },
      ),
      bottomNavigationBar: !phone || landscapePhone
          ? null
          : StyledBottomNav(
              entries: entries,
              selected: selected,
              onSelect: select,
            ),
    );
  }
}

class _HubSideRail extends StatelessWidget {
  final List<({IconData icon, String label})> tabs;
  final List<int> visibleTabs;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final DmToolColors palette;
  final int settingsTabIndex;
  final bool socialBadge;

  const _HubSideRail({
    required this.tabs,
    required this.visibleTabs,
    required this.selectedIndex,
    required this.onSelected,
    required this.palette,
    required this.settingsTabIndex,
    this.socialBadge = false,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      child: Column(
        children: [
          const SizedBox(height: 12),
          for (final i in visibleTabs)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: _SideRailButton(
                icon: tabs[i].icon,
                tooltip: tabs[i].label,
                selected: i == selectedIndex,
                palette: palette,
                showBadge: i == 0 && socialBadge,
                onTap: () => onSelected(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _SideRailButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool selected;
  final DmToolColors palette;
  final bool showBadge;
  final VoidCallback onTap;

  const _SideRailButton({
    required this.icon,
    required this.tooltip,
    required this.selected,
    required this.palette,
    required this.showBadge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: palette.br,
    );
    final size = selected ? 24.0 : 22.0;
    final iconColor = selected
        ? palette.featureCardAccent
        : palette.sidebarLabelSecondary;
    return Material(
      color: selected
          ? palette.featureCardAccent.withValues(alpha: 0.18)
          : Colors.transparent,
      shape: shape,
      child: InkWell(
        onTap: onTap,
        borderRadius: palette.br,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Icon(icon, size: size, color: iconColor),
                if (showBadge)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: palette.featureCardAccent,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1),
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
}

/// Themed mobile bottom navigation. Replaces Material's default NavigationBar
/// so hover/active states respect DmToolColors (accent fill, themed radius,
/// tab text colors).
class _MobileHubNavBar extends StatelessWidget {
  final List<({IconData icon, String label})> tabs;
  final List<int> visibleTabs;
  final int selectedTabIndex;
  final ValueChanged<int> onSelected;
  final DmToolColors palette;
  final int settingsTabIndex;
  final bool socialBadge;

  const _MobileHubNavBar({
    required this.tabs,
    required this.visibleTabs,
    required this.selectedTabIndex,
    required this.onSelected,
    required this.palette,
    required this.settingsTabIndex,
    required this.socialBadge,
  });

  @override
  Widget build(BuildContext context) {
    return StyledNavBar(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(
          children: [
            for (final i in visibleTabs)
              Expanded(
                child: _MobileNavTile(
                  icon: tabs[i].icon,
                  label: tabs[i].label,
                  selected: i == selectedTabIndex,
                  palette: palette,
                  showBadge: i == 0 && socialBadge,
                  onTap: () => onSelected(i),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MobileNavTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final DmToolColors palette;
  final bool showBadge;
  final VoidCallback onTap;

  const _MobileNavTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.palette,
    required this.showBadge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return StyledNavItem(
      selected: selected,
      onTap: onTap,
      builder: (fg) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 1),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(icon, size: selected ? 24 : 22, color: fg),
                if (showBadge)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: palette.featureCardAccent,
                        shape: BoxShape.circle,
                        border: Border.all(color: palette.tabBg, width: 1),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            // Shrinks a hair on narrow phones instead of cutting the word.
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 11,
                  color: fg,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

