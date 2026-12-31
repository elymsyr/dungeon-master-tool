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
import 'battlemap_picker_flow.dart';
import 'map_image_library.dart';

/// Every control of the DM's battle map, one scheme for desktop and phone:
///
/// * [BattleMapBar] — the tools (Move, Measure, Draw, Fog, Images, Undo) and the
///   menus (Map, Grid, Players, Clear). A top bar on desktop, a bottom bar plus
///   a "More" sheet on a phone.
/// * [BattleMapOptions] — floats over the map with the choices of whatever is
///   in hand (which ruler, which fog shape, the selected image...).

/// Height of the phone bar; the session's event log sits this far up on a
/// phone so it clears the bar.
const kBattleMapMobileToolbarHeight = 56.0;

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
    BuildContext context, WidgetRef ref, String encounterId) async {
  final encounter = ref
      .read(combatProvider)
      .encounters
      .where((e) => e.id == encounterId)
      .firstOrNull;
  if (encounter == null) return;
  await ref.read(projectionControllerProvider.notifier).addBattleMap(
        encounterId: encounterId,
        label: encounter.name.isEmpty ? 'Battle Map' : encounter.name,
      );
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      duration: const Duration(seconds: 2),
      content: Text(L10n.of(context)!.bmProjectedToPlayer),
    ));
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

  const BattleMapBar(
      {required this.encounterId, required this.phone, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l = L10n.of(context)!;
    final tool = ref.watch(
        battleMapProvider(encounterId).select((s) => s.activeTool));
    final notifier = ref.read(battleMapProvider(encounterId).notifier);

    Widget group(IconData icon, String label, bool active, VoidCallback onTap) =>
        _BarButton(
            icon: icon,
            label: label,
            active: active,
            onTap: onTap,
            expand: phone);

    final tools = <Widget>[
      group(Icons.pan_tool_outlined, l.bmToolMove,
          tool == BattleMapTool.navigate,
          () => notifier.setTool(BattleMapTool.navigate)),
      group(Icons.straighten, l.bmToolMeasure, _measureTools.contains(tool),
          () => notifier.setTool(notifier.lastMeasureTool)),
      group(Icons.edit_outlined, l.bmDraw, _drawTools.contains(tool),
          () => notifier.setTool(notifier.lastDrawTool)),
      group(
          Icons.cloud,
          l.bmToolFog,
          tool == BattleMapTool.fogAdd || tool == BattleMapTool.fogErase,
          () => notifier.setTool(notifier.lastFogTool)),
      group(Icons.image_outlined, l.bmToolImages, false,
          () => showMapImageLibrary(context, ref, notifier)),
      // Undo greys out when there is nothing to take back.
      ListenableBuilder(
        listenable:
            Listenable.merge([notifier.undoCount, notifier.tokenMoves]),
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
        height: kBattleMapMobileToolbarHeight,
        color: palette.tabBg,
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
            const SizedBox(width: kDiceFabLane), // clear of the dice button
          ],
        ),
      );
    }

    final proj = _projectionOf(ref, encounterId);
    return Container(
      width: double.infinity,
      color: palette.tabBg,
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
              margin: const EdgeInsets.symmetric(horizontal: 4)),
          _BarMenu(
            icon: Icons.map_outlined,
            label: l.bmMenuMap,
            builder: (close) => _MapPanel(
                encounterId: encounterId,
                outer: context,
                outerRef: ref,
                close: close),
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
              margin: const EdgeInsets.symmetric(horizontal: 4)),
          FilledButton.tonalIcon(
            onPressed: () => _castToPlayers(context, ref, encounterId),
            icon: const Icon(Icons.cast, size: 18),
            label: Text(l.bmShowPlayers),
          ),
          if (proj != null) _LockButton(projection: proj),
        ],
      ),
    );
  }

  void _showMoreSheet(
      BuildContext context, WidgetRef ref, String encounterId) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) {
        void close() => Navigator.of(sheet).pop();
        final l = L10n.of(sheet)!;
        Widget title(String text) => Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Text(text,
                  style: Theme.of(sheet).textTheme.titleSmall),
            );
        return ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheet).height * 0.8),
          child: SingleChildScrollView(
            padding: EdgeInsets.only(
                bottom: MediaQuery.paddingOf(sheet).bottom + 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title(l.bmMenuPlayers),
                _PlayersPanel(encounterId: encounterId, withCast: true),
                title(l.bmGrid),
                _GridPanel(encounterId: encounterId, close: close),
                title(l.bmMenuMap),
                _MapPanel(
                    encounterId: encounterId,
                    outer: context,
                    outerRef: ref,
                    close: close),
                title(l.bmMenuClear),
                _ClearPanel(encounterId: encounterId, close: close),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BarButton extends StatelessWidget {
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
    final color = active ? palette.tabIndicator : palette.tabText;
    return Opacity(
      opacity: onTap == null ? 0.35 : 1,
      child: InkWell(
        onTap: onTap,
        borderRadius: palette.br,
        child: Container(
          constraints: BoxConstraints(minWidth: expand ? 0 : 52),
          padding: EdgeInsets.symmetric(horizontal: expand ? 0 : 4, vertical: 4),
          margin: expand
              ? const EdgeInsets.symmetric(horizontal: 1, vertical: 2)
              : null,
          decoration: BoxDecoration(
            color: active ? palette.tabIndicator.withValues(alpha: 0.18) : null,
            borderRadius: palette.br,
            border: Border.all(
                color: active ? palette.tabIndicator : Colors.transparent),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(height: 2),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: expand ? 10 : 11, color: color, height: 1.1)),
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

  const _BarMenu(
      {required this.icon, required this.label, required this.builder});

  @override
  Widget build(BuildContext context) {
    final controller = MenuController();
    return MenuAnchor(
      controller: controller,
      menuChildren: [
        SizedBox(width: 320, child: builder(controller.close)),
      ],
      child: _BarButton(
        icon: icon,
        label: label,
        active: false,
        onTap: () =>
            controller.isOpen ? controller.close() : controller.open(),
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
      icon: Icon(locked ? Icons.lock : Icons.lock_open, size: 20),
      onPressed: () => ref
          .read(projectionControllerProvider.notifier)
          .setBattleMapLocked(projection.id, !locked),
    );
  }
}

// ===========================================================================
// Menu panels (shared by the desktop menus and the phone sheet)
// ===========================================================================

class _Row extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? detail;
  final VoidCallback? onTap;

  const _Row(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.detail});

  @override
  Widget build(BuildContext context) => ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        leading: Icon(icon, size: 20),
        title: Text(label),
        subtitle: detail == null ? null : Text(detail!),
        enabled: onTap != null,
        onTap: onTap,
      );
}

class _Switch extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const _Switch(
      {required this.label, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => SwitchListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        title: Text(label),
        value: value,
        onChanged: onChanged,
      );
}

class _Stepper extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;

  const _Stepper(
      {required this.label,
      required this.value,
      required this.onMinus,
      required this.onPlus});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
        child: Row(
          children: [
            Expanded(
                child: Text(label, style: const TextStyle(fontSize: 13))),
            IconButton(
                onPressed: onMinus,
                icon: const Icon(Icons.remove_circle_outline, size: 20)),
            SizedBox(
                width: 44,
                child: Text(value, textAlign: TextAlign.center)),
            IconButton(
                onPressed: onPlus,
                icon: const Icon(Icons.add_circle_outline, size: 20)),
          ],
        ),
      );
}

class _MapPanel extends ConsumerWidget {
  final String encounterId;

  /// The bar's context and ref: they outlive the menu / sheet that closes
  /// before the picker opens.
  final BuildContext outer;
  final WidgetRef outerRef;
  final VoidCallback close;

  const _MapPanel(
      {required this.encounterId,
      required this.outer,
      required this.outerRef,
      required this.close});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = L10n.of(context)!;
    final notifier = ref.read(battleMapProvider(encounterId).notifier);
    void pick({required bool add}) {
      close();
      if (!outer.mounted) return;
      openBattlemapPicker(outer, outerRef, notifier, add: add);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Row(
            icon: Icons.map_outlined,
            label: l.bmOpenMapImage,
            onTap: () => pick(add: false)),
        _Row(
            icon: Icons.add_photo_alternate_outlined,
            label: l.bmAddMap,
            detail: l.bmAddMapTooltip,
            onTap: () => pick(add: true)),
        _Row(
            icon: Icons.fit_screen,
            label: l.bmFit,
            onTap: () {
              notifier.resetView();
              close();
            }),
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
    final s = ref.watch(battleMapProvider(encounterId).select((s) => (
          visible: s.gridVisible,
          coords: s.gridCoordinates,
          snap: s.gridSnap,
          cell: s.cellSize,
          size: s.gridSize,
          width: s.canvasWidth,
          height: s.canvasHeight,
          feet: s.feetPerCell,
          diagonal: s.diagonalRule,
        )));
    final notifier = ref.read(battleMapProvider(encounterId).notifier);
    final across = s.width / s.cell;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Switch(
            label: l.bmShowGrid,
            value: s.visible,
            onChanged: notifier.setGridVisible),
        _Switch(
            label: l.bmCoordinates,
            value: s.coords,
            onChanged: s.visible ? notifier.setGridCoordinates : null),
        _Switch(
            label: l.bmSnapToGrid,
            value: s.snap,
            onChanged: notifier.setGridSnap),
        _Row(
            icon: Icons.grid_4x4,
            label: l.bmAlignGrid,
            detail: l.bmAlignHint,
            onTap: () {
              close();
              notifier.setTool(BattleMapTool.gridAlign);
            }),
        _Stepper(
          label:
              '${l.bmSquaresAcross}  (× ${(s.height / s.cell).toStringAsFixed(1)})',
          value: across.toStringAsFixed(
              (across - across.round()).abs() < 0.05 ? 0 : 1),
          onMinus: across > 1.5
              ? () => notifier.setGridColumns(across.round() - 1.0)
              : null,
          onPlus: across < 200
              ? () => notifier.setGridColumns(across.round() + 1.0)
              : null,
        ),
        _Stepper(
          label: l.bmSquareSize,
          value: s.cell.toStringAsFixed(
              (s.cell - s.cell.round()).abs() < 0.05 ? 0 : 1),
          onMinus: s.cell > 10
              ? () => notifier.setGridSize(s.cell.round() - 1)
              : null,
          onPlus: s.cell < 300
              ? () => notifier.setGridSize(s.cell.round() + 1)
              : null,
        ),
        _Stepper(
          label: l.bmFeetPerCell,
          value: '${s.feet}',
          onMinus:
              s.feet > 1 ? () => notifier.setFeetPerCell(s.feet - 1) : null,
          onPlus:
              s.feet < 100 ? () => notifier.setFeetPerCell(s.feet + 1) : null,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l.bmDiagonalRule, style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 4),
              SegmentedButton<int>(
                showSelectedIcon: false,
                segments: [
                  for (final r in DiagonalRule.values)
                    ButtonSegment(
                        value: r.index,
                        label: Text(diagonalRuleLabel(r),
                            style: const TextStyle(fontSize: 12))),
                ],
                selected: {diagonalRuleFromInt(s.diagonal).index},
                onSelectionChanged: (v) => notifier.setDiagonalRule(v.first),
              ),
            ],
          ),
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
    final s = ref.watch(battleMapProvider(encounterId).select((s) => (
          hp: s.showAllHp,
          hud: s.hideTokenHud,
          token: s.tokenSize,
          cell: s.cellSize,
        )));
    final notifier = ref.read(battleMapProvider(encounterId).notifier);
    final proj = _projectionOf(ref, encounterId);
    final cells = s.token / s.cell;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (withCast)
          _Row(
              icon: Icons.cast,
              label: l.bmShowPlayers,
              onTap: () => _castToPlayers(context, ref, encounterId)),
        if (withCast && proj != null)
          _Switch(
            label: l.bmLockPlayerView,
            value: proj.viewportLocked,
            onChanged: (v) => ref
                .read(projectionControllerProvider.notifier)
                .setBattleMapLocked(proj.id, v),
          ),
        _Switch(
            label: l.bmPlayersSeeMonsterHp,
            value: s.hp,
            onChanged: notifier.setShowAllHp),
        _Switch(
            label: l.bmPlayersSeeBars,
            value: !s.hud,
            onChanged: (v) => notifier.setHideTokenHud(!v)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Text(
              '${l.bmTokenSize}: ${l.bmCells(cells.toStringAsFixed(2))}',
              style: const TextStyle(fontSize: 13)),
        ),
        Slider(
          value: cells.clamp(0.25, 6.0),
          min: 0.25,
          max: 6,
          divisions: 23,
          onChanged: (v) =>
              notifier.setGlobalTokenSize((v * s.cell).round()),
          // Kept even if no token is moved afterwards.
          onChangeEnd: (_) => notifier.persistTokenPositions(),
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
        battleMapProvider(encounterId).select((s) => s.activeLayer));
    final notifier = ref.read(battleMapProvider(encounterId).notifier);
    final onLayer = l.bmOnLayer(_layerName(layer, l));
    VoidCallback then(VoidCallback action) => () {
          action();
          close();
        };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Row(
            icon: Icons.cleaning_services_outlined,
            label: l.bmClearPen,
            detail: onLayer,
            onTap: then(() => notifier.clearAnnotation(layer: layer))),
        _Row(
            icon: Icons.straighten_outlined,
            label: l.bmClearMeasure,
            detail: onLayer,
            onTap: then(() => notifier.clearMeasurements(layer: layer))),
        _Row(
            icon: Icons.format_shapes_outlined,
            label: l.bmClearShapeItems,
            detail: onLayer,
            onTap: then(() => notifier.clearShapes(layer: layer))),
        _Row(
            icon: Icons.route_outlined,
            label: l.bmClearTrailItems,
            onTap: then(notifier.clearTokenMoves)),
        _Row(
            icon: Icons.delete_sweep_outlined,
            label: l.bmClearEverything,
            detail: l.bmClearEverythingHint,
            onTap: then(notifier.clearAll)),
      ],
    );
  }
}

// ===========================================================================
// Options of the tool / selection in hand
// ===========================================================================

class BattleMapOptions extends ConsumerWidget {
  final String encounterId;

  const BattleMapOptions({required this.encounterId, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l = L10n.of(context)!;
    final s = ref.watch(battleMapProvider(encounterId).select((s) => (
          tool: s.activeTool,
          layer: s.activeLayer,
          fog: s.fogShape,
          squares: s.alignSquares,
          cell: s.cellSize,
          image: s.selectedImage,
        )));
    final notifier = ref.read(battleMapProvider(encounterId).notifier);

    Widget chip(IconData icon, String label, VoidCallback onTap,
            {bool selected = false}) =>
        _Chip(icon: icon, label: label, onTap: onTap, selected: selected);

    Widget gap() => Container(
        width: 1,
        height: 24,
        color: palette.sidebarDivider,
        margin: const EdgeInsets.symmetric(horizontal: 4));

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
          child: _ChipFace(
              icon: s.layer == ShapeLayer.gm
                  ? Icons.visibility_off_outlined
                  : Icons.layers_outlined,
              label: _layerName(s.layer, l),
              selected: s.layer == ShapeLayer.gm),
        );

    Widget color() => PenColorButton(
        color: notifier.drawColor,
        palette: palette,
        tooltip: l.bmDrawColor,
        swatchSize: 18);

    final image = s.image;
    final List<Widget> items;
    if (s.tool == BattleMapTool.navigate) {
      if (image == null) return const SizedBox.shrink();
      items = [
        chip(image.hidden ? Icons.visibility : Icons.visibility_off,
            image.hidden ? l.bmReveal : l.bmHide,
            () => notifier.toggleImageHidden(image.id),
            selected: image.hidden),
        chip(image.locked ? Icons.lock : Icons.lock_open,
            image.locked ? l.bmUnlock : l.bmLock,
            () => notifier.toggleImageLocked(image.id),
            selected: image.locked),
        chip(Icons.flip_to_front, l.bmFront,
            () => notifier.bringImageToFront(image.id)),
        chip(Icons.copy, l.bmDuplicate,
            () => notifier.duplicateImage(image.id)),
        chip(Icons.delete_outline, l.bmDeleteImage,
            () => notifier.deleteImage(image.id)),
        chip(Icons.check, l.bmDone, () => notifier.selectImage(null)),
      ];
    } else if (_measureTools.contains(s.tool)) {
      items = [
        for (final t in _measureTools)
          chip(battleMapToolLook(t, l).$1, battleMapToolLook(t, l).$2,
              () => notifier.setTool(t),
              selected: s.tool == t),
        gap(),
        color(),
        layerPicker(),
      ];
    } else if (_drawTools.contains(s.tool)) {
      items = [
        for (final t in _drawTools)
          chip(battleMapToolLook(t, l).$1, battleMapToolLook(t, l).$2,
              () => notifier.setTool(t),
              selected: s.tool == t),
        gap(),
        color(),
        layerPicker(),
      ];
    } else if (s.tool == BattleMapTool.fogAdd ||
        s.tool == BattleMapTool.fogErase) {
      items = [
        for (final t in const [BattleMapTool.fogErase, BattleMapTool.fogAdd])
          chip(battleMapToolLook(t, l).$1, battleMapToolLook(t, l).$2,
              () => notifier.setTool(t),
              selected: s.tool == t),
        gap(),
        chip(Icons.gesture, l.bmFogFree,
            () => notifier.setFogShape(FogShape.free),
            selected: s.fog == FogShape.free),
        chip(Icons.crop_square, l.bmRectangle,
            () => notifier.setFogShape(FogShape.rect),
            selected: s.fog == FogShape.rect),
        chip(Icons.circle_outlined, l.bmCircle,
            () => notifier.setFogShape(FogShape.circle),
            selected: s.fog == FogShape.circle),
        gap(),
        chip(Icons.cloud_queue, l.bmCoverAll, () => notifier.fillFog()),
        chip(Icons.wb_sunny_outlined, l.bmRevealAll,
            () => notifier.clearFog()),
      ];
    } else {
      // Grid alignment.
      Widget stepper(String label, String value, VoidCallback onMinus,
              VoidCallback onPlus) =>
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: const TextStyle(fontSize: 12)),
            IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onMinus,
                icon: const Icon(Icons.remove_circle_outline, size: 18)),
            Text(value, style: const TextStyle(fontSize: 12)),
            IconButton(
                visualDensity: VisualDensity.compact,
                onPressed: onPlus,
                icon: const Icon(Icons.add_circle_outline, size: 18)),
          ]);
      Widget arrow(IconData icon, Offset delta) => IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: l.bmShiftGrid,
          onPressed: () => notifier.nudgeGrid(delta),
          icon: Icon(icon, size: 18));
      items = [
        stepper(
            l.bmSquaresInBox,
            '${s.squares}',
            () => notifier.setAlignSquares(s.squares - 1),
            () => notifier.setAlignSquares(s.squares + 1)),
        gap(),
        Text(l.bmShiftGrid, style: const TextStyle(fontSize: 12)),
        arrow(Icons.arrow_back, const Offset(-1, 0)),
        arrow(Icons.arrow_upward, const Offset(0, -1)),
        arrow(Icons.arrow_downward, const Offset(0, 1)),
        arrow(Icons.arrow_forward, const Offset(1, 0)),
        gap(),
        stepper(l.bmSquareSizeShort, s.cell.toStringAsFixed(1),
            () => notifier.nudgeCell(-0.25), () => notifier.nudgeCell(0.25)),
        gap(),
        chip(Icons.restart_alt, l.bmResetGrid, notifier.resetAlignment),
        chip(Icons.check, l.bmDone,
            () => notifier.setTool(BattleMapTool.navigate),
            selected: true),
      ];
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: palette.tabBg.withValues(alpha: 0.96),
          elevation: 4,
          borderRadius: palette.br,
          child: Padding(
            padding: const EdgeInsets.all(4),
            // Wraps: nothing hides off screen on a narrow phone.
            child: Wrap(
              spacing: 2,
              runSpacing: 2,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: items,
            ),
          ),
        ),
        if (s.tool == BattleMapTool.gridAlign)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Material(
              color: Colors.black.withValues(alpha: 0.7),
              borderRadius: palette.br,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Text(l.bmAlignHint,
                    textAlign: TextAlign.center,
                    style:
                        const TextStyle(color: Colors.white, fontSize: 12)),
              ),
            ),
          ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Chip(
      {required this.icon,
      required this.label,
      required this.onTap,
      required this.selected});

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        borderRadius: Theme.of(context).extension<DmToolColors>()!.br,
        child: _ChipFace(icon: icon, label: label, selected: selected),
      );
}

class _ChipFace extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;

  const _ChipFace(
      {required this.icon, required this.label, required this.selected});

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final color = selected ? palette.tabIndicator : palette.tabText;
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: selected ? palette.tabIndicator.withValues(alpha: 0.18) : null,
        borderRadius: palette.br,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: color),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12, color: color)),
        ],
      ),
    );
  }
}

/// The phone's "show to players" button, floating over the map.
class BattleMapCastButton extends ConsumerWidget {
  final String encounterId;

  const BattleMapCastButton({required this.encounterId, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final casting = _projectionOf(ref, encounterId) != null;
    return Material(
      color: palette.tabBg.withValues(alpha: 0.9),
      shape: const CircleBorder(),
      elevation: 3,
      child: IconButton(
        tooltip: L10n.of(context)!.bmShowPlayers,
        icon: Icon(casting ? Icons.cast_connected : Icons.cast, size: 22),
        color: casting ? palette.tabIndicator : palette.tabText,
        onPressed: () => _castToPlayers(context, ref, encounterId),
      ),
    );
  }
}
