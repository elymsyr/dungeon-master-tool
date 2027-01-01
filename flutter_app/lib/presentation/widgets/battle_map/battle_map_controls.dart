import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/combat_provider.dart';
import '../../../application/providers/projection_provider.dart';
import '../../../domain/entities/projection/projection_item.dart';
import '../../../domain/value_objects/grid_distance.dart';
import '../../../domain/value_objects/map_shape.dart';
import '../../l10n/app_localizations.dart';
import '../../screens/battle_map/battle_map_notifier.dart';
import '../../theme/dm_tool_colors.dart';
import '../dice/dice_fab.dart';
import '../pen_color_picker.dart';
import '../styled/kit.dart';
import 'battle_map_style.dart';
import 'battlemap_picker_flow.dart';
import 'map_image_library.dart';
import 'saved_battles.dart';

/// Every control of the DM's battle map, one scheme for desktop and phone:
///
/// * [BattleMapBar] — the tools (Move, Measure, Draw, Fog, Images, Undo) and the
///   menus (Map, Grid, Players, Clear). A top bar on desktop, a bottom bar plus
///   a "More" sheet on a phone.
/// * [BattleMapOptions] — floats over the map with the choices of whatever is
///   in hand (which ruler, which fog shape, the selected image...).

/// Height of the phone bar; the session's event log sits this far up on a
/// phone so it clears the bar.
const kBattleMapMobileToolbarHeight = 46.0;

/// Height of the session's combat bar on a phone.
const kPhoneCombatBarHeight = 40.0;

/// Buttons of that bar: narrow enough that all of them fit a 360 px phone,
/// without Android's 48 px padding that would make the bar taller than planned.
final battleMapPhoneIconStyle = IconButton.styleFrom(
  minimumSize: const Size(36, 36),
  padding: EdgeInsets.zero,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  visualDensity: VisualDensity.standard,
);

/// Label + icon of every tool, for the bar and the options.
(IconData, String) battleMapToolLook(BattleMapTool t, L10n l) => switch (t) {
  BattleMapTool.navigate => (Icons.pan_tool_outlined, l.bmToolMove),
  BattleMapTool.ruler => (Icons.straighten, l.bmRuler),
  BattleMapTool.circle => (Icons.radio_button_unchecked, l.bmCircle),
  BattleMapTool.aoeCone => (Icons.change_history, l.bmCone),
  BattleMapTool.aoeLine => (Icons.horizontal_rule, l.bmAoeLine),
  BattleMapTool.aoeCircle => (Icons.lens, l.bmSphere),
  BattleMapTool.aoeSquare => (Icons.square, l.bmCube),
  BattleMapTool.aoeSector => (Icons.pie_chart_outline, l.bmSector),
  BattleMapTool.draw => (Icons.edit_outlined, l.bmPen),
  BattleMapTool.line => (Icons.show_chart, l.bmLine),
  BattleMapTool.rect => (Icons.crop_square, l.bmRectangle),
  BattleMapTool.text => (Icons.text_fields, l.bmText),
  BattleMapTool.eraseMark => (Icons.auto_fix_normal, l.bmErase),
  BattleMapTool.fogAdd => (Icons.cloud, l.bmFogCover),
  BattleMapTool.fogErase => (Icons.cloud_off, l.bmFogReveal),
  BattleMapTool.gridAlign => (Icons.grid_4x4, l.bmAlignGrid),
};

const _measureTools = [
  BattleMapTool.ruler,
  BattleMapTool.circle,
  BattleMapTool.aoeCone,
  BattleMapTool.aoeLine,
  BattleMapTool.aoeCircle,
  BattleMapTool.aoeSquare,
  BattleMapTool.aoeSector,
];

const _drawTools = [
  BattleMapTool.draw,
  BattleMapTool.line,
  BattleMapTool.rect,
  BattleMapTool.text,
  BattleMapTool.eraseMark,
];

String _layerName(ShapeLayer layer, L10n l) => switch (layer) {
  ShapeLayer.background => l.bmLayerBackground,
  ShapeLayer.object => l.bmLayerObject,
  ShapeLayer.gm => l.bmLayerGmOnly,
};

Future<void> _castToPlayers(
  BuildContext context,
  WidgetRef ref,
  String encounterId,
) async {
  final encounter = ref
      .read(combatProvider)
      .encounters
      .where((e) => e.id == encounterId)
      .firstOrNull;
  if (encounter == null) return;
  await ref
      .read(projectionControllerProvider.notifier)
      .addBattleMap(
        encounterId: encounterId,
        label: encounter.name.isEmpty ? 'Battle Map' : encounter.name,
      );
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(L10n.of(context)!.bmProjectedToPlayer),
      ),
    );
}

BattleMapProjection? _projectionOf(WidgetRef ref, String encounterId) => ref
    .watch(projectionControllerProvider)
    .items
    .whereType<BattleMapProjection>()
    .where((p) => p.encounterId == encounterId)
    .firstOrNull;

// ===========================================================================
// Bar
// ===========================================================================

class BattleMapBar extends ConsumerWidget {
  final String encounterId;
  final bool phone;

  const BattleMapBar({
    required this.encounterId,
    required this.phone,
    super.key,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l = L10n.of(context)!;
    final tool = ref.watch(
      battleMapProvider(encounterId).select((s) => s.activeTool),
    );
    final notifier = ref.read(battleMapProvider(encounterId).notifier);

    Widget group(
      IconData icon,
      String label,
      bool active,
      VoidCallback onTap,
    ) => _BarButton(
      icon: icon,
      label: label,
      active: active,
      onTap: onTap,
      expand: phone,
    );

    final tools = <Widget>[
      group(
        Icons.pan_tool_outlined,
        l.bmToolMove,
        tool == BattleMapTool.navigate,
        () => notifier.setTool(BattleMapTool.navigate),
      ),
      group(
        Icons.straighten,
        l.bmToolMeasure,
        _measureTools.contains(tool),
        () => notifier.setTool(notifier.lastMeasureTool),
      ),
      group(
        Icons.edit_outlined,
        l.bmDraw,
        _drawTools.contains(tool),
        () => notifier.setTool(notifier.lastDrawTool),
      ),
      group(
        Icons.cloud,
        l.bmToolFog,
        tool == BattleMapTool.fogAdd || tool == BattleMapTool.fogErase,
        () => notifier.setTool(notifier.lastFogTool),
      ),
      // A phone has room for one button for maps and images together.
      if (phone)
        group(
          Icons.map_outlined,
          l.bmMenuMap,
          false,
          () => _showMapSheet(context, ref, encounterId),
        )
      else
        group(
          Icons.image_outlined,
          l.bmToolImages,
          false,
          () => showMapImageLibrary(context, ref, notifier),
        ),
      // Undo greys out when there is nothing to take back.
      ListenableBuilder(
        listenable: Listenable.merge([notifier.undoCount, notifier.tokenMoves]),
        builder: (context, _) => _BarButton(
          icon: Icons.undo,
          label: l.bmUndo,
          active: false,
          expand: phone,
          onTap: notifier.canUndo ? notifier.undo : null,
        ),
      ),
    ];

    if (phone) {
      return Container(
        height: palette.isStyled ? 54 : kBattleMapMobileToolbarHeight,
        color: palette.isStyled ? palette.canvasBg : palette.tabBg,
        child: Row(
          children: [
            for (final t in tools) Expanded(child: t),
            Expanded(
              child: _BarButton(
                icon: Icons.more_horiz,
                label: l.bmMore,
                active: tool == BattleMapTool.gridAlign,
                expand: true,
                onTap: () => _showMoreSheet(context, ref, encounterId),
              ),
            ),
            // Clear of the dice button, which the styled layouts keep in the nav.
            if (!palette.isStyled) const SizedBox(width: kDiceFabLane),
          ],
        ),
      );
    }

    final proj = _projectionOf(ref, encounterId);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: palette.isStyled ? palette.canvasBg : palette.tabBg,
        border: palette.isBook
            ? Border(bottom: BorderSide(color: palette.sidebarDivider))
            : null,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: Wrap(
        spacing: 0,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ...tools,
          Container(
            width: 1,
            height: 32,
            color: palette.sidebarDivider,
            margin: const EdgeInsets.symmetric(horizontal: 4),
          ),
          _BarMenu(
            icon: Icons.map_outlined,
            label: l.bmMenuMap,
            builder: (close) => _MapPanel(
              encounterId: encounterId,
              outer: context,
              outerRef: ref,
              close: close,
            ),
          ),
          _BarMenu(
            icon: Icons.grid_on,
            label: l.bmGrid,
            builder: (close) =>
                _GridPanel(encounterId: encounterId, close: close),
          ),
          _BarMenu(
            icon: Icons.groups_outlined,
            label: l.bmMenuPlayers,
            builder: (close) => _PlayersPanel(encounterId: encounterId),
          ),
          _BarMenu(
            icon: Icons.delete_sweep_outlined,
            label: l.bmMenuClear,
            builder: (close) =>
                _ClearPanel(encounterId: encounterId, close: close),
          ),
          Container(
            width: 1,
            height: 32,
            color: palette.sidebarDivider,
            margin: const EdgeInsets.symmetric(horizontal: 4),
          ),
          _BarButton(
            icon: proj == null ? Icons.cast : Icons.cast_connected,
            label: l.bmShowPlayers,
            active: proj != null,
            onTap: () => _castToPlayers(context, ref, encounterId),
          ),
          if (proj != null) _LockButton(projection: proj),
        ],
      ),
    );
  }

  /// Phone: everything about the map picture, one tap from the file picker.
  void _showMapSheet(BuildContext context, WidgetRef ref, String encounterId) {
    final notifier = ref.read(battleMapProvider(encounterId).notifier);
    final hasMap = notifier.current.mapPath != null;
    _showSheet(context, (sheet, close) {
      final l = L10n.of(sheet)!;
      return [
        _SheetCard(
          title: l.sessionCombat,
          children: [
            BattleMapMenuRow(
              icon: Icons.bookmark_add_outlined,
              label: l.bmSaveBattle,
              onTap: () {
                close();
                if (context.mounted) {
                  unawaited(showSaveBattleDialog(context, ref, encounterId));
                }
              },
            ),
          ],
        ),
        _SheetCard(
          title: l.bmOpenMapImage,
          children: _mapSources(
            sheet,
            context,
            ref,
            notifier,
            close,
            withFree: true,
          ),
        ),
        if (hasMap)
          _SheetCard(
            title: l.bmAddMap,
            children: _mapSources(
              sheet,
              context,
              ref,
              notifier,
              close,
              add: true,
            ),
          ),
        _SheetCard(
          title: l.bmMenuMap,
          children: [
            BattleMapMenuRow(
              icon: Icons.image_outlined,
              label: l.bmImagesTitle,
              onTap: () {
                close();
                if (context.mounted) {
                  showMapImageLibrary(context, ref, notifier);
                }
              },
            ),
            BattleMapMenuRow(
              icon: Icons.fit_screen,
              label: l.bmFit,
              onTap: () {
                notifier.resetView();
                close();
              },
            ),
          ],
        ),
      ];
    });
  }

  void _showMoreSheet(BuildContext context, WidgetRef ref, String encounterId) {
    _showSheet(context, (sheet, close) {
      final l = L10n.of(sheet)!;
      return [
        _SheetCard(
          title: l.bmMenuPlayers,
          children: [
            _PlayersPanel(encounterId: encounterId, withCast: true),
          ],
        ),
        _SheetCard(
          title: l.bmGrid,
          children: [_GridPanel(encounterId: encounterId, close: close)],
        ),
        _SheetCard(
          title: l.bmMenuClear,
          children: [_ClearPanel(encounterId: encounterId, close: close)],
        ),
      ];
    });
  }
}

/// A bottom sheet of titled cards, in the app's colours and corners.
void _showSheet(
  BuildContext context,
  List<Widget> Function(BuildContext sheet, VoidCallback close) cards,
) {
  final palette = Theme.of(context).extension<DmToolColors>()!;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: palette.isStyled ? null : palette.uiPopupBg,
    shape: palette.isStyled
        ? null
        : RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: palette.cbr.topLeft),
            side: BorderSide(color: palette.uiPopupBorder),
          ),
    builder: (sheet) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(sheet).height * 0.8,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.paddingOf(sheet).bottom + 12,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: cards(sheet, () => Navigator.of(sheet).pop()),
        ),
      ),
    ),
  );
}

/// "Free map" with the colour it will have beside it.
class BattleMapFreeRow extends StatelessWidget {
  final BattleMapNotifier notifier;
  final VoidCallback onTap;

  const BattleMapFreeRow({
    required this.notifier,
    required this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l = L10n.of(context)!;
    return Row(
      children: [
        Expanded(
          child: BattleMapMenuRow(
            icon: Icons.format_color_fill,
            label: l.bmFreeMap,
            onTap: onTap,
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: PenColorButton(
            color: notifier.freeMapColor,
            palette: palette,
            tooltip: l.bmFreeMapColor,
          ),
        ),
      ],
    );
  }
}

/// The ways to get a map: a device file, a location's battlemaps or a plain
/// one. [context] and [ref] must outlive the sheet.
void showLoadMapSheet(
  BuildContext context,
  WidgetRef ref,
  BattleMapNotifier notifier,
) {
  _showSheet(context, (sheet, close) {
    return [
      _SheetCard(
        title: L10n.of(sheet)!.bmLoadBattleMap,
        children: _mapSources(
          sheet,
          context,
          ref,
          notifier,
          close,
          withFree: true,
        ),
      ),
    ];
  });
}

List<Widget> _mapSources(
  BuildContext sheet,
  BuildContext context,
  WidgetRef ref,
  BattleMapNotifier notifier,
  VoidCallback close, {
  bool add = false,
  bool withFree = false,
}) {
  final l = L10n.of(sheet)!;
  // The caller's context and ref outlive the sheet that closes first.
  void pick(BattlemapSource source) {
    close();
    if (!context.mounted) return;
    openBattlemapPicker(context, ref, notifier, add: add, source: source);
  }

  return [
    BattleMapMenuRow(
      icon: Icons.folder_open,
      label: l.bmPickFromDevice,
      detail: l.bmImageFormats,
      onTap: () => pick(BattlemapSource.device),
    ),
    BattleMapMenuRow(
      icon: Icons.place_outlined,
      label: l.bmPickFromLocations,
      onTap: () => pick(BattlemapSource.location),
    ),
    if (withFree)
      BattleMapFreeRow(
        notifier: notifier,
        onTap: () {
          close();
          if (context.mounted) unawaited(notifier.applyFreeMap(context));
        },
      ),
  ];
}

class _SheetCard extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SheetCard({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (palette.isStyled)
            Padding(
              padding: const EdgeInsets.only(left: 4, top: 6),
              child: StyledSection(title),
            )
          else
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 6),
            child: Text(
              title,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: palette.tabIndicator,
              ),
            ),
          ),
          Material(
            color: palette.isBook
                ? Colors.transparent
                : palette.isGallery
                ? palette.sidebarFilterBg
                : palette.featureCardBg,
            shape: RoundedRectangleBorder(
              borderRadius: palette.isStyled ? palette.r(14) : palette.br,
              side: palette.isStyled
                  ? BorderSide.none
                  : BorderSide(color: palette.featureCardBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BarButton extends StatelessWidget {
  /// Rulebook: a word under its sign, ruled when in hand. Gallery: a pill.
  Widget _styled(DmToolColors p) {
    final filled = active && p.isGallery;
    final color = filled
        ? inkOn(p.tabActiveText)
        : active
        ? p.headInk
        : p.tabActiveText;
    return Opacity(
      opacity: onTap == null ? 0.35 : 1,
      child: Material(
        color: filled ? p.tabActiveText : Colors.transparent,
        borderRadius: p.r(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: BoxConstraints(minWidth: expand ? 0 : 58),
            height: expand ? 50 : 52,
            padding: EdgeInsets.symmetric(horizontal: expand ? 1 : 8),
            foregroundDecoration: active && p.isBook
                ? BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: p.headInk, width: 3),
                    ),
                  )
                : null,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(height: 3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: p.uiFont,
                      fontSize: expand ? 11 : (p.isBook ? 14 : 12.5),
                      fontWeight: active ? FontWeight.bold : FontWeight.w500,
                      color: color,
                      height: 1.1,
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

  final IconData icon;
  final String label;
  final bool active;
  final bool expand;
  final VoidCallback? onTap;

  const _BarButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    if (palette.isStyled) return _styled(palette);
    final color = active ? palette.tabIndicator : palette.tabText;
    return Opacity(
      opacity: onTap == null ? 0.35 : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: palette.br,
        child: Container(
          constraints: BoxConstraints(minWidth: expand ? 0 : 52),
          padding: EdgeInsets.symmetric(
            horizontal: expand ? 0 : 4,
            vertical: expand ? 2 : 4,
          ),
          margin: expand
              ? const EdgeInsets.symmetric(horizontal: 1, vertical: 2)
              : null,
          decoration: BoxDecoration(
            color: active ? palette.tabIndicator.withValues(alpha: 0.18) : null,
            borderRadius: palette.br,
            border: Border.all(
              color: active ? palette.tabIndicator : Colors.transparent,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: expand ? 18 : 20, color: color),
              SizedBox(height: expand ? 1 : 2),
              // Shrinks rather than cuts a label on a narrow phone.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: expand ? 9.5 : 11,
                    color: color,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A bar button that drops a panel of controls under itself. The panel stays
/// open while its switches and steppers are used.
class _BarMenu extends StatelessWidget {
  final IconData icon;
  final String label;
  final Widget Function(VoidCallback close) builder;

  const _BarMenu({
    required this.icon,
    required this.label,
    required this.builder,
  });

  @override
  Widget build(BuildContext context) {
    final controller = MenuController();
    return MenuAnchor(
      controller: controller,
      style: battleMapMenuStyle(Theme.of(context).extension<DmToolColors>()!),
      menuChildren: [SizedBox(width: 320, child: builder(controller.close))],
      child: _BarButton(
        icon: icon,
        label: label,
        active: false,
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

class _LockButton extends ConsumerWidget {
  final BattleMapProjection projection;

  const _LockButton({required this.projection});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context)!;
    final locked = projection.viewportLocked;
    return IconButton(
      tooltip: locked ? l.bmPlayerViewLocked : l.bmPlayerViewFollows,
      isSelected: locked,
      icon: Icon(
        locked ? Icons.lock : Icons.lock_open,
        size: 20,
        color: locked
            ? Theme.of(context).extension<DmToolColors>()!.tabIndicator
            : null,
      ),
      onPressed: () => ref
          .read(projectionControllerProvider.notifier)
          .setBattleMapLocked(projection.id, !locked),
    );
  }
}

// ===========================================================================
// Menu panels (shared by the desktop menus and the phone sheet)
// ===========================================================================

class _Stepper extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  const _Stepper({
    required this.label,
    required this.value,
    required this.onMinus,
    required this.onPlus,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).extension<DmToolColors>()!.uiPopupText;
    final style = TextStyle(fontSize: 13, color: color);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 3, 10, 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          BattleMapSquareButton(icon: Icons.remove, onPressed: onMinus),
          SizedBox(
            width: 44,
            child: Text(value, textAlign: TextAlign.center, style: style),
          ),
          BattleMapSquareButton(icon: Icons.add, onPressed: onPlus),
        ],
      ),
    );
  }
}

class _MapPanel extends ConsumerWidget {
  final String encounterId;

  /// The bar's context and ref: they outlive the menu / sheet that closes
  /// before the picker opens.
  final BuildContext outer;
  final WidgetRef outerRef;
  final VoidCallback close;

  const _MapPanel({
    required this.encounterId,
    required this.outer,
    required this.outerRef,
    required this.close,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context)!;
    final notifier = ref.read(battleMapProvider(encounterId).notifier);
    void pick({required bool add}) {
      final at = (context.findRenderObject() as RenderBox?)
          ?.localToGlobal(Offset.zero);
      close();
      if (!outer.mounted) return;
      openBattlemapPicker(outer, outerRef, notifier, add: add, at: at);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BattleMapMenuRow(
          icon: Icons.map_outlined,
          label: l.bmOpenMapImage,
          onTap: () => pick(add: false),
        ),
        BattleMapFreeRow(
          notifier: notifier,
          onTap: () {
            close();
            if (outer.mounted) unawaited(notifier.applyFreeMap(outer));
          },
        ),
        BattleMapMenuRow(
          icon: Icons.add_photo_alternate_outlined,
          label: l.bmAddMap,
          detail: l.bmAddMapTooltip,
          onTap: () => pick(add: true),
        ),
        BattleMapMenuRow(
          icon: Icons.fit_screen,
          label: l.bmFit,
          onTap: () {
            notifier.resetView();
            close();
          },
        ),
        Divider(
          height: 9,
          color: Theme.of(context).extension<DmToolColors>()!.uiPopupBorder,
        ),
        BattleMapMenuRow(
          icon: Icons.bookmark_add_outlined,
          label: l.bmSaveBattle,
          onTap: () {
            close();
            if (outer.mounted) {
              unawaited(showSaveBattleDialog(outer, outerRef, encounterId));
            }
          },
        ),
      ],
    );
  }
}

class _GridPanel extends ConsumerWidget {
  final String encounterId;
  final VoidCallback close;

  const _GridPanel({required this.encounterId, required this.close});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context)!;
    final s = ref.watch(
      battleMapProvider(encounterId).select(
        (s) => (
          visible: s.gridVisible,
          coords: s.gridCoordinates,
          snap: s.gridSnap,
          cell: s.cellSize,
          size: s.gridSize,
          width: s.canvasWidth,
          height: s.canvasHeight,
          feet: s.feetPerCell,
          diagonal: s.diagonalRule,
        ),
      ),
    );
    final notifier = ref.read(battleMapProvider(encounterId).notifier);
    final across = s.width / s.cell;
    final palette = Theme.of(context).extension<DmToolColors>()!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        BattleMapCheckRow(
          label: l.bmShowGrid,
          value: s.visible,
          onChanged: notifier.setGridVisible,
        ),
        BattleMapCheckRow(
          label: l.bmSnapToGrid,
          value: s.snap,
          onChanged: notifier.setGridSnap,
        ),
        BattleMapMenuRow(
          icon: Icons.grid_4x4,
          label: l.bmAlignGrid,
          detail: l.bmAlignHint,
          onTap: () {
            close();
            notifier.setTool(BattleMapTool.gridAlign);
          },
        ),
        _Stepper(
          label: l.bmSquaresAcross,
          value: '${across.round()}',
          onMinus: across > 1.5
              ? () => notifier.setGridColumns(across.round() - 1.0)
              : null,
          onPlus: across < 200
              ? () => notifier.setGridColumns(across.round() + 1.0)
              : null,
        ),
        BattleMapAdvanced(
          label: l.bmAdvanced,
          children: [
            BattleMapCheckRow(
              label: l.bmCoordinates,
              value: s.coords,
              onChanged: s.visible ? notifier.setGridCoordinates : null,
            ),
            _Stepper(
              label: l.bmFeetPerCell,
              value: '${s.feet}',
              onMinus: s.feet > 1
                  ? () => notifier.setFeetPerCell(s.feet - 1)
                  : null,
              onPlus: s.feet < 100
                  ? () => notifier.setFeetPerCell(s.feet + 1)
                  : null,
            ),
            _Stepper(
              label: l.bmSquareSize,
              value: s.cell.toStringAsFixed(
                (s.cell - s.cell.round()).abs() < 0.05 ? 0 : 1,
              ),
              onMinus: s.cell > 10
                  ? () => notifier.setGridSize(s.cell.round() - 1)
                  : null,
              onPlus: s.cell < 300
                  ? () => notifier.setGridSize(s.cell.round() + 1)
                  : null,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.bmDiagonalRule,
                    style: TextStyle(fontSize: 13, color: palette.uiPopupText),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final r in DiagonalRule.values)
                        BattleMapChip(
                          label: diagonalRuleLabel(r),
                          color: palette.uiPopupText,
                          selected: diagonalRuleFromInt(s.diagonal) == r,
                          onTap: () => notifier.setDiagonalRule(r.index),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _PlayersPanel extends ConsumerWidget {
  final String encounterId;

  /// The phone sheet carries cast and lock itself; the desktop bar already
  /// shows them.
  final bool withCast;

  const _PlayersPanel({required this.encounterId, this.withCast = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context)!;
    final s = ref.watch(
      battleMapProvider(encounterId).select(
        (s) => (
          hp: s.showAllHp,
          hud: s.hideTokenHud,
          token: s.tokenSize,
          cell: s.cellSize,
        ),
      ),
    );
    final notifier = ref.read(battleMapProvider(encounterId).notifier);
    final proj = _projectionOf(ref, encounterId);
    final cells = s.token / s.cell;
    final palette = Theme.of(context).extension<DmToolColors>()!;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (withCast)
          BattleMapMenuRow(
            icon: Icons.cast,
            label: l.bmShowPlayers,
            onTap: () => _castToPlayers(context, ref, encounterId),
          ),
        if (withCast && proj != null)
          BattleMapCheckRow(
            label: l.bmLockPlayerView,
            value: proj.viewportLocked,
            onChanged: (v) => ref
                .read(projectionControllerProvider.notifier)
                .setBattleMapLocked(proj.id, v),
          ),
        BattleMapCheckRow(
          label: l.bmPlayersSeeMonsterHp,
          value: s.hp,
          onChanged: notifier.setShowAllHp,
        ),
        BattleMapCheckRow(
          label: l.bmPlayersSeeBars,
          value: !s.hud,
          onChanged: (v) => notifier.setHideTokenHud(!v),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
          child: Text(
            '${l.bmTokenSize}: ${l.bmCells(cells.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), ''))}',
            style: TextStyle(fontSize: 13, color: palette.uiPopupText),
          ),
        ),
        SliderTheme(
          data: battleMapSliderTheme(palette),
          child: Slider(
            value: cells.clamp(0.25, 6.0),
            min: 0.25,
            max: 6,
            divisions: 23,
            onChanged: (v) => notifier.setGlobalTokenSize((v * s.cell).round()),
            // Kept even if no token is moved afterwards.
            onChangeEnd: (_) => notifier.persistTokenPositions(),
          ),
        ),
      ],
    );
  }
}

class _ClearPanel extends ConsumerWidget {
  final String encounterId;
  final VoidCallback close;

  const _ClearPanel({required this.encounterId, required this.close});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context)!;
    final layer = ref.watch(
      battleMapProvider(encounterId).select((s) => s.activeLayer),
    );
    final notifier = ref.read(battleMapProvider(encounterId).notifier);
    final onLayer = l.bmOnLayer(_layerName(layer, l));
    VoidCallback then(VoidCallback action) => () {
      action();
      close();
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BattleMapMenuRow(
          icon: Icons.cleaning_services_outlined,
          label: l.bmClearPen,
          detail: onLayer,
          onTap: then(() => notifier.clearAnnotation(layer: layer)),
        ),
        BattleMapMenuRow(
          icon: Icons.straighten_outlined,
          label: l.bmClearMeasure,
          detail: onLayer,
          onTap: then(() => notifier.clearMeasurements(layer: layer)),
        ),
        BattleMapMenuRow(
          icon: Icons.format_shapes_outlined,
          label: l.bmClearShapeItems,
          detail: onLayer,
          onTap: then(() => notifier.clearShapes(layer: layer)),
        ),
        BattleMapMenuRow(
          icon: Icons.route_outlined,
          label: l.bmClearTrailItems,
          onTap: then(notifier.clearTokenMoves),
        ),
        BattleMapMenuRow(
          icon: Icons.delete_sweep_outlined,
          label: l.bmClearEverything,
          detail: l.bmClearEverythingHint,
          onTap: then(notifier.clearAll),
        ),
      ],
    );
  }
}

// ===========================================================================
// Options of the tool / selection in hand
// ===========================================================================

class BattleMapOptions extends ConsumerStatefulWidget {
  final String encounterId;

  const BattleMapOptions({required this.encounterId, super.key});

  @override
  ConsumerState<BattleMapOptions> createState() => _BattleMapOptionsState();
}

class _BattleMapOptionsState extends ConsumerState<BattleMapOptions> {
  /// Grid alignment's nudge buttons, hidden until asked for.
  bool _fine = false;

  @override
  Widget build(BuildContext context) {
    final encounterId = widget.encounterId;
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l = L10n.of(context)!;
    final s = ref.watch(
      battleMapProvider(encounterId).select(
        (s) => (
          tool: s.activeTool,
          layer: s.activeLayer,
          fog: s.fogShape,
          squares: s.alignSquares,
          cell: s.cellSize,
          image: s.selectedImage,
        ),
      ),
    );
    final notifier = ref.read(battleMapProvider(encounterId).notifier);

    Widget chip(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool selected = false,
      Color? color,
    }) => BattleMapChip(
      icon: icon,
      label: label,
      onTap: onTap,
      selected: selected,
      color: color,
    );

    Widget gap() => Container(
      width: 1,
      height: 24,
      color: palette.sidebarDivider,
      margin: const EdgeInsets.symmetric(horizontal: 4),
    );

    Widget layerPicker() => PopupMenuButton<ShapeLayer>(
      tooltip: l.bmShapeLayer,
      onSelected: notifier.setActiveLayer,
      itemBuilder: (_) => [
        for (final layer in ShapeLayer.values)
          CheckedPopupMenuItem(
            value: layer,
            checked: layer == s.layer,
            child: Text(_layerName(layer, l)),
          ),
      ],
      child: BattleMapChip(
        icon: s.layer == ShapeLayer.gm
            ? Icons.visibility_off_outlined
            : Icons.layers_outlined,
        label: _layerName(s.layer, l),
        selected: s.layer == ShapeLayer.gm,
      ),
    );

    Widget color() => PenColorButton(
      color: notifier.drawColor,
      palette: palette,
      tooltip: l.bmDrawColor,
      swatchSize: 18,
    );

    final image = s.image;
    final List<Widget> items;
    if (s.tool == BattleMapTool.navigate) {
      if (image == null) return const SizedBox.shrink();
      items = [
        chip(
          image.hidden ? Icons.visibility : Icons.visibility_off,
          image.hidden ? l.bmReveal : l.bmHide,
          () => notifier.toggleImageHidden(image.id),
          selected: image.hidden,
        ),
        chip(
          image.locked ? Icons.lock : Icons.lock_open,
          image.locked ? l.bmUnlock : l.bmLock,
          () => notifier.toggleImageLocked(image.id),
          selected: image.locked,
        ),
        chip(
          Icons.flip_to_front,
          l.bmFront,
          () => notifier.bringImageToFront(image.id),
        ),
        chip(
          Icons.copy,
          l.bmDuplicate,
          () => notifier.duplicateImage(image.id),
        ),
        chip(
          Icons.delete_outline,
          l.bmDeleteImage,
          () => notifier.deleteImage(image.id),
          color: palette.dangerBtnBg,
        ),
        chip(Icons.check, l.bmDone, () => notifier.selectImage(null)),
      ];
    } else if (_measureTools.contains(s.tool)) {
      items = [
        for (final t in _measureTools)
          chip(
            battleMapToolLook(t, l).$1,
            battleMapToolLook(t, l).$2,
            () => notifier.setTool(t),
            selected: s.tool == t,
          ),
        gap(),
        color(),
        layerPicker(),
      ];
    } else if (_drawTools.contains(s.tool)) {
      items = [
        for (final t in _drawTools)
          chip(
            battleMapToolLook(t, l).$1,
            battleMapToolLook(t, l).$2,
            () => notifier.setTool(t),
            selected: s.tool == t,
          ),
        gap(),
        color(),
        layerPicker(),
      ];
    } else if (s.tool == BattleMapTool.fogAdd ||
        s.tool == BattleMapTool.fogErase) {
      items = [
        for (final t in const [BattleMapTool.fogErase, BattleMapTool.fogAdd])
          chip(
            battleMapToolLook(t, l).$1,
            battleMapToolLook(t, l).$2,
            () => notifier.setTool(t),
            selected: s.tool == t,
          ),
        gap(),
        chip(
          Icons.gesture,
          l.bmFogFree,
          () => notifier.setFogShape(FogShape.free),
          selected: s.fog == FogShape.free,
        ),
        chip(
          Icons.crop_square,
          l.bmRectangle,
          () => notifier.setFogShape(FogShape.rect),
          selected: s.fog == FogShape.rect,
        ),
        chip(
          Icons.circle_outlined,
          l.bmCircle,
          () => notifier.setFogShape(FogShape.circle),
          selected: s.fog == FogShape.circle,
        ),
        gap(),
        chip(Icons.cloud_queue, l.bmCoverAll, () => notifier.fillFog()),
        chip(Icons.wb_sunny_outlined, l.bmRevealAll, () => notifier.clearFog()),
      ];
    } else {
      // Grid alignment.
      final text = TextStyle(fontSize: 12, color: palette.uiFloatingText);
      Widget stepper(
        String label,
        String value,
        VoidCallback onMinus,
        VoidCallback onPlus,
      ) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: text),
          const SizedBox(width: 4),
          BattleMapSquareButton(icon: Icons.remove, onPressed: onMinus),
          const SizedBox(width: 4),
          Text(value, style: text),
          const SizedBox(width: 4),
          BattleMapSquareButton(icon: Icons.add, onPressed: onPlus),
        ],
      );
      Widget arrow(IconData icon, Offset delta) => BattleMapSquareButton(
        icon: icon,
        tooltip: l.bmShiftGrid,
        onPressed: () => notifier.nudgeGrid(delta),
      );
      items = [
        if (_fine) ...[
          stepper(
            l.bmSquaresInBox,
            '${s.squares}',
            () => notifier.setAlignSquares(s.squares - 1),
            () => notifier.setAlignSquares(s.squares + 1),
          ),
          gap(),
          Text(l.bmShiftGrid, style: text),
          arrow(Icons.arrow_back, const Offset(-1, 0)),
          arrow(Icons.arrow_upward, const Offset(0, -1)),
          arrow(Icons.arrow_downward, const Offset(0, 1)),
          arrow(Icons.arrow_forward, const Offset(1, 0)),
          gap(),
          stepper(
            l.bmSquareSizeShort,
            s.cell.toStringAsFixed(1),
            () => notifier.nudgeCell(-0.25),
            () => notifier.nudgeCell(0.25),
          ),
          gap(),
        ],
        chip(
          Icons.tune,
          l.bmAdvanced,
          () => setState(() => _fine = !_fine),
          selected: _fine,
        ),
        chip(Icons.restart_alt, l.bmResetGrid, notifier.resetAlignment),
        chip(
          Icons.check,
          l.bmDone,
          () => notifier.setTool(BattleMapTool.navigate),
          selected: true,
        ),
      ];
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        BattleMapFloating(
          // Wraps: nothing hides off screen on a narrow phone.
          child: Wrap(
            spacing: 2,
            runSpacing: 2,
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: items,
          ),
        ),
        if (s.tool == BattleMapTool.gridAlign)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: BattleMapFloating(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                l.bmAlignHint,
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.uiFloatingText, fontSize: 12),
              ),
            ),
          ),
      ],
    );
  }
}

/// The phone's "show to players" button, in the session's combat bar.
class BattleMapCastButton extends ConsumerWidget {
  final String encounterId;

  const BattleMapCastButton({required this.encounterId, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final casting = _projectionOf(ref, encounterId) != null;
    return IconButton(
      tooltip: L10n.of(context)!.bmShowPlayers,
      style: battleMapPhoneIconStyle,
      icon: Icon(casting ? Icons.cast_connected : Icons.cast, size: 18),
      color: casting ? palette.tabIndicator : null,
      onPressed: () => _castToPlayers(context, ref, encounterId),
    );
  }
}
