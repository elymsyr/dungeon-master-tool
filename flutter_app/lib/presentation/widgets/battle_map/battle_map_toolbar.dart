import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/combat_provider.dart';
import '../../../application/providers/projection_provider.dart';
import '../../../domain/entities/projection/projection_item.dart';
import '../../../domain/value_objects/grid_distance.dart';
import '../../../domain/value_objects/map_shape.dart';
import '../../screens/battle_map/battle_map_notifier.dart';
import '../../theme/dm_tool_colors.dart';
import 'battlemap_picker_flow.dart';
import 'draw_tools_button.dart';
import '../pen_color_picker.dart';
import '../../l10n/app_localizations.dart';

typedef _ToolbarState = ({
  BattleMapTool activeTool,
  bool gridVisible,
  bool gridSnap,
  bool showAllHp,
  bool hideTokenHud,
  bool gridCoordinates,
  int gridSize,
  int feetPerCell,
  int tokenSize,
  int diagonalRule,
  ShapeLayer activeLayer,
  int canvasWidth,
  int canvasHeight,
});

/// DM battle map toolbar — 3 rows:
/// Row 1: View controls (reset, token size slider, map image picker)
/// Row 2: Tool selector + fog/draw action buttons
/// Row 3: Grid controls
class BattleMapToolbar extends ConsumerWidget {
  final String encounterId;

  const BattleMapToolbar({required this.encounterId, super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    // Selective watch — only rebuild when toolbar-relevant fields change,
    // not on pan/zoom/token moves/fog/annotation/measurements.
    final tb = ref.watch(battleMapProvider(encounterId).select((s) => (
      activeTool: s.activeTool,
      gridVisible: s.gridVisible,
      gridSnap: s.gridSnap,
      showAllHp: s.showAllHp,
      hideTokenHud: s.hideTokenHud,
      gridCoordinates: s.gridCoordinates,
      gridSize: s.gridSize,
      feetPerCell: s.feetPerCell,
      tokenSize: s.tokenSize,
      diagonalRule: s.diagonalRule,
      activeLayer: s.activeLayer,
      canvasWidth: s.canvasWidth,
      canvasHeight: s.canvasHeight,
    )));
    final notifier = ref.read(battleMapProvider(encounterId).notifier);

    return Container(
      color: palette.tabBg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildRow1(context, ref, palette, tb, notifier),
          Divider(height: 1, color: palette.sidebarDivider),
          _buildRow2(context, palette, tb, notifier),
          Divider(height: 1, color: palette.sidebarDivider),
          _buildRow3(context, palette, tb, notifier),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Row 1: View + Token Size + Map Picker
  // -------------------------------------------------------------------------

  Widget _buildRow1(BuildContext context, WidgetRef ref, DmToolColors palette, _ToolbarState mapState, BattleMapNotifier notifier) {
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          const SizedBox(width: 4),
          // Reset view
          _ToolbarButton(
            icon: Icons.fit_screen,
            tooltip: L10n.of(context)!.bmResetView,
            palette: palette,
            onPressed: notifier.resetView,
          ),
          const SizedBox(width: 8),
          // Map image picker
          _ToolbarButton(
            icon: Icons.image_outlined,
            tooltip: L10n.of(context)!.bmOpenMapImage,
            palette: palette,
            onPressed: () async {
              await openBattlemapPicker(context, ref, notifier);
            },
          ),
          const SizedBox(width: 8),
          // Combine another map with the current one
          _ToolbarButton(
            icon: Icons.add_photo_alternate_outlined,
            tooltip: L10n.of(context)!.bmAddMapTooltip,
            palette: palette,
            onPressed: () async {
              await openBattlemapPicker(context, ref, notifier, add: true);
            },
          ),
          const SizedBox(width: 8),
          // Project to player screen
          _ToolbarButton(
            icon: Icons.cast,
            tooltip: L10n.of(context)!.bmProjectTooltip,
            palette: palette,
            onPressed: () async {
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
                    label: encounter.name.isEmpty
                        ? 'Battle Map'
                        : encounter.name,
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
            },
          ),
          // Player viewport lock toggle — only visible when this encounter
          // is currently being projected. Locked = DM zooms privately.
          _ProjectionLockButton(
            encounterId: encounterId,
            palette: palette,
          ),
          const SizedBox(width: 8),
          // Show all HP — reveal monster/NPC HP to players on every projection
          // output (cast / online share / second window). Default off.
          Tooltip(
            message: L10n.of(context)!.bmShowHpTooltip,
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: Checkbox(
                    value: mapState.showAllHp,
                    onChanged: (v) => notifier.setShowAllHp(v ?? false),
                    activeColor: palette.tabIndicator,
                    side: BorderSide(color: palette.tabText.withValues(alpha: 0.5)),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(width: 4),
                Text(L10n.of(context)!.bmShowHp, style: TextStyle(fontSize: 12, color: palette.tabText)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Clean tokens — hide HP bar + condition badge under tokens on the
          // player projection (name stays). Default off.
          Tooltip(
            message: L10n.of(context)!.bmCleanTokensTooltip,
            child: Row(
              children: [
                SizedBox(
                  width: 20,
                  height: 20,
                  child: Checkbox(
                    value: mapState.hideTokenHud,
                    onChanged: (v) => notifier.setHideTokenHud(v ?? false),
                    activeColor: palette.tabIndicator,
                    side: BorderSide(color: palette.tabText.withValues(alpha: 0.5)),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
                const SizedBox(width: 4),
                Text(L10n.of(context)!.bmCleanTokens, style: TextStyle(fontSize: 12, color: palette.tabText)),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Token size label
          Text(
            L10n.of(context)!.bmTokenLabel,
            style: TextStyle(fontSize: 11, color: palette.tabText),
          ),
          const SizedBox(width: 4),
          // Token size slider (in cell units)
          SizedBox(
            width: 120,
            child: SliderTheme(
              data: SliderThemeData(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                activeTrackColor: palette.tabIndicator,
                thumbColor: palette.tabIndicator,
                overlayColor: palette.tabIndicator.withValues(alpha: 0.2),
                inactiveTrackColor: palette.sidebarDivider,
              ),
              child: Slider(
                value: (mapState.tokenSize / mapState.gridSize).clamp(0.25, 6.0),
                min: 0.25,
                max: 6.0,
                divisions: 23,
                onChanged: (cells) => notifier.setGlobalTokenSize((cells * mapState.gridSize).round()),
              ),
            ),
          ),
          Text(
            L10n.of(context)!.bmCells((mapState.tokenSize / mapState.gridSize).toStringAsFixed(2)),
            style: TextStyle(fontSize: 11, color: palette.tabText),
          ),
          const Spacer(),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Row 2: Tool selector + fog/draw actions
  // -------------------------------------------------------------------------

  Widget _buildRow2(BuildContext context, DmToolColors palette, _ToolbarState mapState, BattleMapNotifier notifier) {
    // Wrap (not Row) so the tools flow to a second line when the window is too
    // narrow instead of overflowing.
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Wrap(
        spacing: 2,
        runSpacing: 4,
        alignment: WrapAlignment.start,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _ToolButton(tool: BattleMapTool.navigate, icon: Icons.pan_tool_outlined, tooltip: L10n.of(context)!.bmNavigate, mapState: mapState, notifier: notifier, palette: palette),
          ValueListenableBuilder<Map<String, TokenMove>>(
            valueListenable: notifier.tokenMoves,
            builder: (context, moves, _) => Opacity(
              opacity: moves.isEmpty ? 0.35 : 1,
              child: _ToolbarButton(icon: Icons.undo, tooltip: L10n.of(context)!.bmMoveUndo, palette: palette, onPressed: moves.isEmpty ? null : notifier.undoTokenMove),
            ),
          ),
          // All measure / AoE / shape tools merged into one picker button.
          DrawToolsButton(activeTool: mapState.activeTool, notifier: notifier, palette: palette),
          _ToolButton(tool: BattleMapTool.eraseMark, icon: Icons.auto_fix_normal, tooltip: L10n.of(context)!.bmEraseTooltip, mapState: mapState, notifier: notifier, palette: palette),
          _ToolButton(tool: BattleMapTool.draw, icon: Icons.edit_outlined, tooltip: L10n.of(context)!.bmDraw, mapState: mapState, notifier: notifier, palette: palette),
          PenColorButton(color: notifier.drawColor, palette: palette, tooltip: L10n.of(context)!.bmDrawColor, swatchSize: 18),
          _ToolButton(tool: BattleMapTool.fogAdd, icon: Icons.cloud, tooltip: L10n.of(context)!.bmAddFog, mapState: mapState, notifier: notifier, palette: palette),
          _ToolButton(tool: BattleMapTool.fogErase, icon: Icons.cloud_off, tooltip: L10n.of(context)!.bmEraseFog, mapState: mapState, notifier: notifier, palette: palette),
          Container(width: 1, height: 24, color: palette.sidebarDivider, margin: const EdgeInsets.symmetric(horizontal: 6)),
          _ToolbarButton(icon: Icons.cloud_queue, tooltip: L10n.of(context)!.bmFillFog, palette: palette, onPressed: () async { await notifier.fillFog(); }),
          _ToolbarButton(icon: Icons.wb_sunny_outlined, tooltip: L10n.of(context)!.bmClearFog, palette: palette, onPressed: () async { await notifier.clearFog(); }),
          Container(width: 1, height: 24, color: palette.sidebarDivider, margin: const EdgeInsets.symmetric(horizontal: 6)),
          _ToolbarButton(icon: Icons.cleaning_services_outlined, tooltip: L10n.of(context)!.bmClearDrawing, palette: palette, onPressed: () => notifier.clearAnnotation(layer: mapState.activeLayer)),
          _ToolbarButton(icon: Icons.straighten_outlined, tooltip: L10n.of(context)!.bmClearMarks, palette: palette, onPressed: () => notifier.clearMeasurements(layer: mapState.activeLayer)),
          _ToolbarButton(icon: Icons.format_shapes_outlined, tooltip: L10n.of(context)!.bmClearShapes, palette: palette, onPressed: () => notifier.clearShapes(layer: mapState.activeLayer)),
          _ToolbarButton(icon: Icons.route_outlined, tooltip: L10n.of(context)!.bmClearTrails, palette: palette, onPressed: notifier.clearTokenMoves),
          Container(width: 1, height: 24, color: palette.sidebarDivider, margin: const EdgeInsets.symmetric(horizontal: 6)),
          _ToolbarButton(icon: Icons.delete_sweep_outlined, tooltip: L10n.of(context)!.sessionClearAll, palette: palette, onPressed: () async { await notifier.clearAll(); }),
        ],
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Row 3: Grid controls
  // -------------------------------------------------------------------------

  Widget _buildRow3(BuildContext context, DmToolColors palette, _ToolbarState mapState, BattleMapNotifier notifier) {
    return Padding(
      // Wrap (not Row) so groups flow to a second line when too narrow.
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Grid toggle
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: Checkbox(
                  value: mapState.gridVisible,
                  onChanged: (v) => notifier.setGridVisible(v ?? false),
                  activeColor: palette.tabIndicator,
                  side: BorderSide(color: palette.tabText.withValues(alpha: 0.5)),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: 4),
              Text(L10n.of(context)!.bmGrid, style: TextStyle(fontSize: 12, color: palette.tabText)),
            ],
          ),
          // Cell coordinates (drawn with the grid)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: Checkbox(
                  value: mapState.gridCoordinates,
                  onChanged: mapState.gridVisible
                      ? (v) => notifier.setGridCoordinates(v ?? false)
                      : null,
                  activeColor: palette.tabIndicator,
                  side: BorderSide(color: palette.tabText.withValues(alpha: 0.5)),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: 4),
              Text(L10n.of(context)!.bmCoordinates, style: TextStyle(fontSize: 12, color: palette.tabText)),
            ],
          ),
          // Grid columns x rows
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(L10n.of(context)!.bmGridColon, style: TextStyle(fontSize: 12, color: palette.tabText)),
              const SizedBox(width: 4),
              _DoubleSpinBox(
                value: mapState.canvasWidth / mapState.gridSize,
                min: 1,
                max: 200,
                palette: palette,
                onChanged: (cols) => notifier.setGridColumns(cols),
              ),
              Text(
                ' x ${(mapState.canvasHeight / mapState.gridSize).toStringAsFixed(1)}',
                style: TextStyle(fontSize: 11, color: palette.tabText.withValues(alpha: 0.6)),
              ),
            ],
          ),
          // Snap toggle
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 20,
                height: 20,
                child: Checkbox(
                  value: mapState.gridSnap,
                  onChanged: (v) => notifier.setGridSnap(v ?? false),
                  activeColor: palette.tabIndicator,
                  side: BorderSide(color: palette.tabText.withValues(alpha: 0.5)),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: 4),
              Text(L10n.of(context)!.bmSnap, style: TextStyle(fontSize: 12, color: palette.tabText)),
            ],
          ),
          // Feet per cell
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(L10n.of(context)!.bmFtPerCell, style: TextStyle(fontSize: 12, color: palette.tabText)),
              const SizedBox(width: 4),
              _SpinBox(
                value: mapState.feetPerCell,
                min: 1,
                max: 100,
                palette: palette,
                onChanged: notifier.setFeetPerCell,
              ),
            ],
          ),
          // Diagonal counting rule
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(L10n.of(context)!.bmDiag, style: TextStyle(fontSize: 12, color: palette.tabText)),
              const SizedBox(width: 4),
              _DiagonalRuleSelector(
                value: mapState.diagonalRule,
                palette: palette,
                onChanged: notifier.setDiagonalRule,
              ),
            ],
          ),
          // Shape layer (Phase 6) — which layer new shapes land on.
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(L10n.of(context)!.bmLayer, style: TextStyle(fontSize: 12, color: palette.tabText)),
              const SizedBox(width: 4),
              _ShapeLayerSelector(
                value: mapState.activeLayer,
                palette: palette,
                onChanged: notifier.setActiveLayer,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Shape layer selector (Background / Object / GM) — Phase 6
// ---------------------------------------------------------------------------

class _ShapeLayerSelector extends StatelessWidget {
  final ShapeLayer value;
  final DmToolColors palette;
  final void Function(ShapeLayer) onChanged;

  const _ShapeLayerSelector({
    required this.value,
    required this.palette,
    required this.onChanged,
  });

  static String _label(BuildContext context, ShapeLayer l) {
    switch (l) {
      case ShapeLayer.background:
        return L10n.of(context)!.bmLayerBackground;
      case ShapeLayer.object:
        return L10n.of(context)!.bmLayerObject;
      case ShapeLayer.gm:
        return 'GM only';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        border: Border.all(color: palette.sidebarDivider),
        borderRadius: palette.br,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: value.index,
          isDense: true,
          dropdownColor: palette.tabBg,
          style: TextStyle(fontSize: 12, color: palette.tabText),
          items: [
            for (final l in ShapeLayer.values)
              DropdownMenuItem(
                value: l.index,
                child: Text(_label(context, l),
                    style: TextStyle(fontSize: 12, color: palette.tabText)),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(shapeLayerFromInt(v));
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Diagonal rule selector (Euclid / 5-10-5 / 5-5-5)
// ---------------------------------------------------------------------------

class _DiagonalRuleSelector extends StatelessWidget {
  final int value;
  final DmToolColors palette;
  final void Function(int) onChanged;

  const _DiagonalRuleSelector({
    required this.value,
    required this.palette,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final rule = diagonalRuleFromInt(value);
    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        border: Border.all(color: palette.sidebarDivider),
        borderRadius: palette.br,
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: rule.index,
          isDense: true,
          dropdownColor: palette.tabBg,
          style: TextStyle(fontSize: 12, color: palette.tabText),
          items: [
            for (final r in DiagonalRule.values)
              DropdownMenuItem(
                value: r.index,
                child: Text(diagonalRuleLabel(r),
                    style: TextStyle(fontSize: 12, color: palette.tabText)),
              ),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Reusable toolbar button
// ---------------------------------------------------------------------------

class _ToolbarButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final DmToolColors palette;
  final VoidCallback? onPressed;

  const _ToolbarButton({
    required this.icon,
    required this.tooltip,
    required this.palette,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onPressed,
        borderRadius: palette.br,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Icon(icon, size: 18, color: palette.tabText),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Tool toggle button (highlights when active)
// ---------------------------------------------------------------------------

class _ToolButton extends StatelessWidget {
  final BattleMapTool tool;
  final IconData icon;
  final String tooltip;
  final _ToolbarState mapState;
  final BattleMapNotifier notifier;
  final DmToolColors palette;

  const _ToolButton({
    required this.tool,
    required this.icon,
    required this.tooltip,
    required this.mapState,
    required this.notifier,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final isActive = mapState.activeTool == tool;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: () => notifier.setTool(tool),
        borderRadius: palette.br,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            color: isActive ? palette.tabIndicator.withValues(alpha: 0.2) : null,
            borderRadius: palette.br,
            border: isActive ? Border.all(color: palette.tabIndicator, width: 1) : null,
          ),
          child: Icon(
            icon,
            size: 18,
            color: isActive ? palette.tabIndicator : palette.tabText,
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Compact integer spinbox
// ---------------------------------------------------------------------------

class _SpinBox extends StatelessWidget {
  final int value;
  final int min;
  final int max;
  final DmToolColors palette;
  final void Function(int) onChanged;

  const _SpinBox({
    required this.value,
    required this.min,
    required this.max,
    required this.palette,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      decoration: BoxDecoration(
        border: Border.all(color: palette.sidebarDivider),
        borderRadius: palette.br,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SpinBtn(
            icon: Icons.remove,
            onPressed: value > min ? () => onChanged(value - 1) : null,
            palette: palette,
          ),
          Container(
            width: 36,
            alignment: Alignment.center,
            child: Text(
              '$value',
              style: TextStyle(fontSize: 11, color: palette.tabActiveText),
            ),
          ),
          _SpinBtn(
            icon: Icons.add,
            onPressed: value < max ? () => onChanged(value + 1) : null,
            palette: palette,
          ),
        ],
      ),
    );
  }
}

class _DoubleSpinBox extends StatelessWidget {
  final double value;
  final double min;
  final double max;
  final DmToolColors palette;
  final void Function(double) onChanged;

  const _DoubleSpinBox({
    required this.value,
    required this.min,
    required this.max,
    required this.palette,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 24,
      decoration: BoxDecoration(
        border: Border.all(color: palette.sidebarDivider),
        borderRadius: palette.br,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SpinBtn(
            icon: Icons.remove,
            onPressed: value > min ? () => onChanged((value - 1).clamp(min, max)) : null,
            palette: palette,
          ),
          Container(
            width: 44,
            alignment: Alignment.center,
            child: Text(
              value.toStringAsFixed(1),
              style: TextStyle(fontSize: 11, color: palette.tabActiveText),
            ),
          ),
          _SpinBtn(
            icon: Icons.add,
            onPressed: value < max ? () => onChanged((value + 1).clamp(min, max)) : null,
            palette: palette,
          ),
        ],
      ),
    );
  }
}

class _SpinBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final DmToolColors palette;

  const _SpinBtn({required this.icon, required this.onPressed, required this.palette});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onPressed,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Icon(icon, size: 12, color: onPressed != null ? palette.tabText : palette.tabText.withValues(alpha: 0.3)),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Player viewport lock toggle — visible only when this encounter is being
// projected. Highlights when locked.
// ---------------------------------------------------------------------------

class _ProjectionLockButton extends ConsumerWidget {
  final String encounterId;
  final DmToolColors palette;

  const _ProjectionLockButton({
    required this.encounterId,
    required this.palette,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final proj = ref
        .watch(projectionControllerProvider)
        .items
        .whereType<BattleMapProjection>()
        .where((p) => p.encounterId == encounterId)
        .firstOrNull;
    if (proj == null) return const SizedBox.shrink();
    final locked = proj.viewportLocked;
    return InkWell(
      onTap: () => ref
          .read(projectionControllerProvider.notifier)
          .setBattleMapLocked(proj.id, !locked),
      borderRadius: palette.br,
      child: Tooltip(
        message: locked
            ? L10n.of(context)!.bmPlayerViewLocked
            : L10n.of(context)!.bmPlayerViewFollows,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            color: locked ? palette.tabIndicator.withValues(alpha: 0.2) : null,
            borderRadius: palette.br,
            border: locked
                ? Border.all(color: palette.tabIndicator, width: 1)
                : null,
          ),
          child: Icon(
            locked ? Icons.lock : Icons.lock_open,
            size: 18,
            color: locked ? palette.tabIndicator : palette.tabText,
          ),
        ),
      ),
    );
  }
}
