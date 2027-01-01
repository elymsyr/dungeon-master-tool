import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/entity_provider.dart';
import '../../../application/providers/projection_provider.dart';
import '../../../application/services/map_image_upload.dart';
import '../../../core/utils/screen_type.dart';
import '../../../domain/entities/mind_map.dart';
import '../../../domain/value_objects/asset_ref.dart';
import '../../theme/dm_tool_colors.dart';
import '../../widgets/asset_ref_image.dart';
import '../../widgets/markdown_text_area.dart';
import '../../widgets/projection/projectable.dart';
import 'mind_map_notifier.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/srd_text.dart';
import '../../../domain/services/content_translator.dart';
import '../../widgets/dispose_on_unmount.dart';
import '../../widgets/styled/reading_text.dart';

/// A single mind-map node widget positioned in canvas-space.
///
/// Supports note (sharp corners), entity (rounded 6px), image, and workspace
/// node types with LOD-aware rendering and edit-mode gating.
class MindMapNodeWidget extends ConsumerStatefulWidget {
  final MindMapNode node;
  final bool isSelected;
  final bool isConnecting;
  final bool canConnectTo;
  final DmToolColors palette;
  final MindMapNotifier notifier;
  final bool editMode;
  final int lodZone;
  final bool showResizeHandle;
  final void Function(String entityId)? onOpenEntity;

  const MindMapNodeWidget({
    super.key,
    required this.node,
    required this.isSelected,
    required this.isConnecting,
    required this.canConnectTo,
    required this.palette,
    required this.notifier,
    this.editMode = false,
    this.lodZone = 0,
    this.showResizeHandle = false,
    this.onOpenEntity,
  });

  @override
  ConsumerState<MindMapNodeWidget> createState() => _MindMapNodeWidgetState();
}

class _MindMapNodeWidgetState extends ConsumerState<MindMapNodeWidget> {
  // Drag state
  Offset? _dragStart;
  Offset? _nodeStartPos;

  // Resize state
  Offset? _resizeStart;
  Size? _sizeAtResizeStart;

  // Inline edit (label — non-edit-mode double-tap rename)
  bool _editingLabel = false;
  late TextEditingController _labelCtrl;

  // Content controller (used in edit mode)
  late TextEditingController _contentCtrl;

  // Mobile explicit-mode gating. On touch devices the node body's
  // pan/drag handlers are suppressed by default so a finger drag inside
  // a note scrolls its text instead of moving the node. Users enter
  // move / resize explicitly via the long-press context menu.
  bool _mobileMoveMode = false;
  bool _mobileResizeMode = false;
  Timer? _mobileModeTimer;
  ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? _mobileModeSnack;

  @override
  void initState() {
    super.initState();
    _labelCtrl = TextEditingController(text: widget.node.label);
    _contentCtrl = TextEditingController(text: widget.node.content);
  }

  @override
  void didUpdateWidget(MindMapNodeWidget old) {
    super.didUpdateWidget(old);
    // Don't reset controllers while user is actively editing (edit mode or inline rename)
    if (old.node.label != widget.node.label &&
        !_editingLabel &&
        !widget.editMode) {
      _labelCtrl.text = widget.node.label;
    }
    if (old.node.content != widget.node.content && !widget.editMode) {
      _contentCtrl.text = widget.node.content;
    }
  }

  @override
  void dispose() {
    _mobileModeTimer?.cancel();
    _mobileModeSnack?.close();
    _labelCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  // -------------------------------------------------------------------------
  // Mobile move/resize mode helpers
  // -------------------------------------------------------------------------

  bool get _isTouchDevice => isPhone(context);

  /// True when the node body's pan handlers should fire. On desktop/tablet
  /// always true; on phones only when move mode is explicitly active.
  bool get _panEnabled => !_isTouchDevice || _mobileMoveMode;

  void _enterMobileMode({required bool move}) {
    _mobileModeTimer?.cancel();
    _mobileModeSnack?.close();
    setState(() {
      _mobileMoveMode = move;
      _mobileResizeMode = !move;
    });
    if (!move) {
      // Resize mode needs the node selected so the canvas renders the
      // corner handles (driven by isSelected there).
      widget.notifier.setSelectedNode(widget.node.id);
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) {
      _mobileModeSnack = messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 30),
          content: Text(
            move
                ? L10n.of(context)!.mindMapDragMove
                : L10n.of(context)!.mindMapDragResize,
          ),
          action: SnackBarAction(label: L10n.of(context)!.btnDone, onPressed: _exitMobileMode),
        ),
      );
      _mobileModeSnack?.closed.then((_) {
        if (!mounted) return;
        if (_mobileMoveMode || _mobileResizeMode) _exitMobileMode();
      });
    }
    _mobileModeTimer = Timer(const Duration(seconds: 30), () {
      if (mounted) _exitMobileMode();
    });
  }

  void _exitMobileMode() {
    _mobileModeTimer?.cancel();
    _mobileModeTimer = null;
    _mobileModeSnack?.close();
    _mobileModeSnack = null;
    if (!mounted) return;
    if (_mobileMoveMode || _mobileResizeMode) {
      setState(() {
        _mobileMoveMode = false;
        _mobileResizeMode = false;
      });
    }
  }

  // -------------------------------------------------------------------------
  // Build
  // -------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final n = widget.node;
    final palette = widget.palette;

    // Workspace nodes are painted by the painter — use a transparent
    // overlay widget for interaction only.
    if (n.nodeType == 'workspace') {
      return _buildWorkspaceOverlay(n, palette);
    }

    final borderColor = widget.isConnecting
        ? palette.tabIndicator
        : widget.canConnectTo
        ? palette.tabIndicator.withValues(alpha: 0.7)
        : widget.isSelected
        ? palette.lineSelected
        : palette.sidebarDivider;

    final borderWidth =
        (widget.isSelected || widget.isConnecting || widget.canConnectTo)
        ? 2.0
        : 1.0;

    final borderRadius = switch (n.nodeType) {
      'note' => BorderRadius.zero,
      'entity' => context.dmRadius(6),
      _ => BorderRadius.zero,
    };

    // LOD zone 1: no shadow, simplified
    final showShadow = widget.lodZone == 0;

    final panEnabled = _panEnabled;
    final showHandles = widget.showResizeHandle || _mobileResizeMode;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Main card — full-body drag + tap + right-click.
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _onTap,
          onSecondaryTapUp: (d) => _showContextMenu(context, d.globalPosition),
          onLongPress: () => _showContextMenu(context, null),
          onPanStart: panEnabled
              ? (d) {
                  _dragStart = d.globalPosition;
                  _nodeStartPos = Offset(n.x, n.y);
                  widget.notifier.setSelectedNode(n.id);
                }
              : null,
          onPanUpdate: panEnabled
              ? (d) {
                  if (_dragStart == null || _nodeStartPos == null) return;
                  final delta = d.globalPosition - _dragStart!;
                  final scale = widget.notifier.viewTransform.value.scale;
                  widget.notifier.updateDragOverride(
                    n.id,
                    _nodeStartPos! + delta / scale,
                  );
                }
              : null,
          onPanEnd: panEnabled
              ? (_) {
                  _dragStart = null;
                  _nodeStartPos = null;
                  widget.notifier.commitDragOverride(n.id);
                  if (_mobileMoveMode) _exitMobileMode();
                }
              : null,
          child: Container(
            width: n.width,
            height: n.height,
            decoration: BoxDecoration(
              color: _nodeColor(n.nodeType, palette),
              borderRadius: borderRadius,
              border: Border.all(color: borderColor, width: borderWidth),
              boxShadow: showShadow
                  ? (widget.isSelected
                        ? [
                            BoxShadow(
                              color: palette.tabIndicator.withValues(
                                alpha: 0.25,
                              ),
                              blurRadius: 8,
                              spreadRadius: 1,
                            ),
                          ]
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ])
                  : null,
            ),
            child: widget.lodZone == 0
                ? _buildContent(n, palette)
                : _buildSimplifiedContent(n, palette),
          ),
        ),

        // Corner resize handles
        if (showHandles) ...[
          _buildCornerHandle('tl', palette),
          _buildCornerHandle('tr', palette),
          _buildCornerHandle('bl', palette),
          _buildCornerHandle('br', palette),
        ],
      ],
    );
  }

  Color _nodeColor(String nodeType, DmToolColors palette) {
    return switch (nodeType) {
      'note' => palette.nodeBgNote,
      'entity' => palette.nodeBgEntity,
      'image' => Colors.transparent,
      _ => palette.tabBg,
    };
  }

  /// Readable text color for this node's own background (see
  /// [DmToolColors.nodeTextOn]); image nodes sit on the canvas.
  Color get _textColor {
    final p = widget.palette;
    final type = widget.node.nodeType;
    return p.nodeTextOn(type == 'image' ? p.canvasBg : _nodeColor(type, p));
  }

  // -------------------------------------------------------------------------
  // Workspace overlay (transparent, for hit-testing only)
  // -------------------------------------------------------------------------

  Widget _buildWorkspaceOverlay(MindMapNode n, DmToolColors palette) {
    // Border hit zone thickness in canvas pixels.
    const borderZone = 16.0;
    // Label zone height at the top.
    const labelZone = 32.0;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Interior zone — intercepts right-click for combined menu.
        // No onPan/onTap so left-click drag passes through to canvas pan.
        // Right-click checks for an edge first — an edge running inside a
        // workspace must open the connection menu, not this one.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onSecondaryTapUp: (d) {
              if (_showEdgeMenuIfHit(context, d.globalPosition, n)) return;
              final canvasPos = Offset(
                n.x - n.width / 2 + d.localPosition.dx,
                n.y - n.height / 2 + d.localPosition.dy,
              );
              _showWorkspaceInteriorMenu(
                context,
                d.globalPosition,
                canvasPos,
                n,
              );
            },
            onLongPress: () =>
                _showWorkspaceInteriorMenu(context, null, Offset(n.x, n.y), n),
            child: const SizedBox.expand(),
          ),
        ),
        // Top edge (includes label area)
        Positioned(
          left: 0,
          top: 0,
          right: 0,
          height: labelZone,
          child: _workspaceHitZone(n),
        ),
        // Bottom edge
        Positioned(
          left: 0,
          bottom: 0,
          right: 0,
          height: borderZone,
          child: _workspaceHitZone(n),
        ),
        // Left edge (between top and bottom zones)
        Positioned(
          left: 0,
          top: labelZone,
          width: borderZone,
          bottom: borderZone,
          child: _workspaceHitZone(n),
        ),
        // Right edge (between top and bottom zones)
        Positioned(
          right: 0,
          top: labelZone,
          width: borderZone,
          bottom: borderZone,
          child: _workspaceHitZone(n),
        ),
        // Corner resize handles for workspace
        if (widget.showResizeHandle) ...[
          _buildCornerHandle('tl', palette),
          _buildCornerHandle('tr', palette),
          _buildCornerHandle('bl', palette),
          _buildCornerHandle('br', palette),
        ],
      ],
    );
  }

  /// Workspace border / label hit zone — tap selects, drag moves,
  /// right-click shows context menu (or the connection menu if an edge
  /// runs through the border).
  Widget _workspaceHitZone(MindMapNode n) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => widget.notifier.setSelectedNode(n.id),
      onSecondaryTapUp: (d) {
        if (_showEdgeMenuIfHit(context, d.globalPosition, n)) return;
        _showContextMenu(context, d.globalPosition);
      },
      onPanStart: (d) {
        _dragStart = d.globalPosition;
        _nodeStartPos = Offset(n.x, n.y);
        widget.notifier.setSelectedNode(n.id);
      },
      onPanUpdate: (d) {
        if (_dragStart == null || _nodeStartPos == null) return;
        final delta = d.globalPosition - _dragStart!;
        final scale = widget.notifier.viewTransform.value.scale;
        widget.notifier.updateDragOverride(
          n.id,
          _nodeStartPos! + delta / scale,
        );
      },
      onPanEnd: (_) {
        _dragStart = null;
        _nodeStartPos = null;
        widget.notifier.commitDragOverride(n.id);
      },
      child: const MouseRegion(
        cursor: SystemMouseCursors.move,
        child: SizedBox.expand(),
      ),
    );
  }

  /// Hit-tests an edge under [globalPosition] (relative to this node's box).
  /// If one is found, selects it and shows the shared connection menu;
  /// returns true. Otherwise returns false so the caller can show its own
  /// context menu — this keeps right-clicks over edges working even when
  /// the pointer sits inside a workspace that would otherwise swallow them.
  bool _showEdgeMenuIfHit(
    BuildContext context,
    Offset globalPosition,
    MindMapNode n,
  ) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return false;
    final nodeLocal = box.globalToLocal(globalPosition);
    final canvasPos = Offset(
      n.x - n.width / 2 + nodeLocal.dx,
      n.y - n.height / 2 + nodeLocal.dy,
    );
    final scale = widget.notifier.viewTransform.value.scale;
    final edgeId = widget.notifier.hitTestEdge(
      canvasPos,
      threshold: MindMapNotifier.edgeContextHitRadius / scale,
    );
    if (edgeId == null) return false;
    widget.notifier.setSelectedEdge(edgeId);
    showMindMapEdgeMenu(
      context,
      globalPosition,
      edgeId,
      widget.notifier,
      widget.palette,
    );
    return true;
  }

  /// Combined context menu for workspace interior — canvas items + workspace items.
  void _showWorkspaceInteriorMenu(
    BuildContext context,
    Offset? globalPos,
    Offset canvasPos,
    MindMapNode n,
  ) {
    final palette = widget.palette;
    final pos = globalPos ?? Offset(n.x, n.y);

    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx + 1, pos.dy + 1),
      color: palette.uiFloatingBg,
      items: [
        // Canvas items
        PopupMenuItem(
          value: 'add_note',
          child: _menuItem(Icons.note_add, 'Add Note', palette),
        ),
        PopupMenuItem(
          value: 'add_image',
          child: _menuItem(Icons.image, 'Add Image', palette),
        ),
        PopupMenuItem(
          value: 'add_workspace',
          child: _menuItem(Icons.grid_view, 'Add Workspace', palette),
        ),
        const PopupMenuDivider(),
        // Workspace-specific items
        PopupMenuItem(
          value: 'rename',
          child: _menuItem(Icons.text_fields, 'Rename Workspace', palette),
        ),
        PopupMenuItem(
          value: 'pick_color',
          child: _menuItem(Icons.palette, 'Pick Color', palette),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'delete',
          child: _menuItem(
            Icons.delete_outline,
            'Delete Workspace',
            palette,
            danger: true,
          ),
        ),
      ],
    ).then((value) {
      if (!mounted || value == null) return;
      switch (value) {
        case 'add_note':
          widget.notifier.addNode(canvasPos, 'note');
        case 'add_image':
          widget.notifier.addNode(canvasPos, 'image');
        case 'add_workspace':
          widget.notifier.addWorkspace(canvasPos);
        case 'rename':
          if (context.mounted) _showRenameDialog(context, n);
        case 'pick_color':
          if (context.mounted) _showColorPickerDialog(context, n);
        case 'delete':
          widget.notifier.deleteNode(n.id);
      }
    });
  }

  // -------------------------------------------------------------------------
  // Content
  // -------------------------------------------------------------------------

  double get _fontSize =>
      (widget.node.style['fontSize'] as num?)?.toDouble() ?? 12.0;

  Widget _buildContent(MindMapNode n, DmToolColors palette) {
    return switch (n.nodeType) {
      'note' => _buildNoteContent(n, palette),
      'entity' => _buildEntityContent(n, palette),
      'image' => _buildImageContent(n, palette),
      _ => _buildNoteContent(n, palette),
    };
  }

  /// LOD zone 1 — simplified: just label, no content body
  Widget _buildSimplifiedContent(MindMapNode n, DmToolColors palette) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Text(
        n.label,
        style: TextStyle(
          fontSize: _fontSize,
          fontWeight: FontWeight.bold,
          color: _textColor,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _buildNoteContent(MindMapNode n, DmToolColors palette) {
    final fs = _fontSize;
    final isEditing = widget.editMode;

    return Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Label
          isEditing
              ? TextField(
                  controller: _labelCtrl,
                  style: TextStyle(
                    fontSize: fs,
                    fontWeight: FontWeight.bold,
                    color: _textColor,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                  ),
                  onChanged: (v) => widget.notifier.updateNodeLabel(n.id, v),
                )
              : Text(
                  n.label,
                  style: TextStyle(
                    fontSize: fs,
                    fontWeight: FontWeight.bold,
                    color: _textColor,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
          const SizedBox(height: 4),
          Divider(height: 1, color: _textColor.withValues(alpha: 0.25)),
          const SizedBox(height: 4),
          // Content — wrap read-only render in a scroll view so finger
          // drags over the text scroll the content (on mobile the parent
          // node's pan is gated off by default, so this is what receives
          // the gesture). In edit mode the TextField handles its own
          // scrolling, so we skip the wrapper there.
          Expanded(
            child: ClipRect(
              child: isEditing
                  ? MarkdownTextArea(
                      controller: _contentCtrl,
                      readOnly: false,
                      expands: true,
                      textAlignVertical: TextAlignVertical.top,
                      textStyle: TextStyle(
                        fontSize: fs - 1,
                        color: _textColor.withValues(alpha: 0.85),
                        height: 1.4,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                        hintText: L10n.of(context)!.mindMapNoteHint,
                      ),
                      onChanged: (v) =>
                          widget.notifier.updateNodeContent(n.id, v),
                    )
                  : SingleChildScrollView(
                      primary: false,
                      physics: const ClampingScrollPhysics(),
                      child: MarkdownTextArea(
                        controller: _contentCtrl,
                        readOnly: true,
                        expands: false,
                        textStyle: TextStyle(
                          fontSize: fs - 1,
                          color: _textColor.withValues(alpha: 0.85),
                          height: 1.4,
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEntityContent(MindMapNode n, DmToolColors palette) {
    if (n.entityId == null) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Text(
          L10n.of(context)!.mindMapNoEntity,
          style: TextStyle(
            fontSize: 10,
            color: _textColor.withValues(alpha: 0.4),
          ),
        ),
      );
    }

    // Watch only this specific entity — not the entire map
    final entity = ref.watch(entityProvider.select((map) => map[n.entityId]));
    if (entity == null) {
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Text(
          L10n.of(context)!.sessionEntityNotFound,
          style: TextStyle(
            fontSize: 10,
            color: _textColor.withValues(alpha: 0.4),
          ),
        ),
      );
    }

    final categories = ref.read(worldSchemaProvider).categories;
    final catSchema = categories
        .where((c) => c.slug == entity.categorySlug)
        .firstOrNull;
    final catColor = catSchema != null
        ? _parseCatColor(catSchema.color)
        : palette.tabIndicator;

    // Collect all portrait images
    final allImages = <String>[
      if (entity.imagePath.isNotEmpty) entity.imagePath,
      ...entity.images,
    ];

    final imagePlaceholder = Container(
      width: n.width * 0.3,
      height: n.height - 16,
      decoration: BoxDecoration(
        color: palette.canvasBg.withValues(alpha: 0.5),
        borderRadius: context.dmRadius(4),
      ),
      child: Icon(
        Icons.person_outline,
        size: 24,
        color: _textColor.withValues(alpha: 0.3),
      ),
    );

    // Mini feature card — mirrors EntityCard default section layout
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Portrait thumbnail (left) — entity images may be local paths or
          // `dmt-asset://` / `dmt-public://` cloud refs; AssetRefImage resolves
          // either.
          if (allImages.isNotEmpty)
            ClipRRect(
              borderRadius: context.dmRadius(4),
              child: AssetRefImage(
                ref: AssetRef(allImages.first),
                width: n.width * 0.35,
                height: n.height - 16,
                fit: BoxFit.cover,
                cacheWidth: (n.width * 0.7).toInt(),
                placeholder: imagePlaceholder,
                errorWidget: imagePlaceholder,
              ),
            )
          else
            imagePlaceholder,
          const SizedBox(width: 8),
          // Info column (right)
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Category badge
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: catColor.withValues(alpha: 0.15),
                    borderRadius: context.dmRadius(4),
                  ),
                  child: Text(
                    catSchema != null
                        ? srdText(context, ContentTranslator.schemaScope, catSchema.name)
                        : entity.categorySlug,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                      color: catColor,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                // Name
                Text(
                  srdName(context, entity),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: _textColor,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                // Description
                if (entity.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Expanded(
                    child: Text(
                      entity.description,
                      style: TextStyle(
                        fontSize: 10,
                        color: _textColor.withValues(alpha: 0.7),
                        height: 1.3,
                      ),
                      overflow: TextOverflow.fade,
                    ),
                  ),
                ],
                // Source + Tags row at bottom
                if (entity.source.isNotEmpty || entity.tags.isNotEmpty) ...[
                  const Spacer(),
                  Divider(
                    height: 1,
                    color: _textColor.withValues(alpha: 0.15),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      if (entity.source.isNotEmpty)
                        Expanded(
                          child: Text(
                            entity.source,
                            style: TextStyle(
                              fontSize: 9,
                              color: _textColor.withValues(alpha: 0.5),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      if (entity.tags.isNotEmpty)
                        Expanded(
                          child: Text(
                            entity.tags.join(', '),
                            style: TextStyle(
                              fontSize: 9,
                              color: _textColor.withValues(alpha: 0.5),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.end,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static final _catColorCache = <String, Color>{};

  Color _parseCatColor(String hex) {
    return _catColorCache.putIfAbsent(hex, () {
      var h = hex.replaceAll('#', '');
      if (h.length == 6) h = 'FF$h';
      return Color(int.parse(h, radix: 16));
    });
  }

  Widget _buildImagePlaceholder(DmToolColors palette) {
    return Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(color: palette.tabBg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.image_outlined,
            size: 28,
            color: palette.tabText.withValues(alpha: 0.4),
          ),
          const SizedBox(height: 4),
          Text(
            L10n.of(context)!.mindMapSetImageHint,
            style: TextStyle(
              fontSize: 10,
              color: palette.tabText.withValues(alpha: 0.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildImageContent(MindMapNode n, DmToolColors palette) {
    if (n.imageUrl == null || n.imageUrl!.isEmpty) {
      return _buildImagePlaceholder(palette);
    }
    // imageUrl may be a legacy local path or a `dmt-asset://` cloud ref —
    // both flow through AssetRefImage (cloud refs download + cache on first
    // render).
    return ClipRRect(
      child: AssetRefImage(
        ref: AssetRef(n.imageUrl!),
        fit: BoxFit.cover,
        width: n.width,
        height: n.height,
        cacheWidth: (n.width * 2).toInt(),
        placeholder: _buildImagePlaceholder(palette),
        errorWidget: _buildImagePlaceholder(palette),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Tap
  // -------------------------------------------------------------------------

  void _onTap() {
    if (widget.canConnectTo) {
      widget.notifier.connectTo(widget.node.id);
    } else {
      widget.notifier.setSelectedNode(widget.node.id);
    }
  }

  // -------------------------------------------------------------------------
  // Unified context menu — all node types
  // -------------------------------------------------------------------------

  void _showContextMenu(BuildContext context, Offset? globalPos) {
    final palette = widget.palette;
    final n = widget.node;
    final currentFontSize = (n.style['fontSize'] as num?)?.toDouble() ?? 12.0;

    final items = <PopupMenuEntry<String>>[];

    // --- Type-specific items first (above divider) ---

    if (n.nodeType == 'entity' && n.entityId != null) {
      items.add(
        PopupMenuItem(
          value: 'inspect',
          child: _menuItem(Icons.open_in_new, 'Inspect', palette),
        ),
      );
    }

    if (n.nodeType == 'image') {
      items.add(
        PopupMenuItem(
          value: 'set_image',
          child: _menuItem(Icons.image_outlined, 'Change Image', palette),
        ),
      );
      if (n.imageUrl != null && n.imageUrl!.isNotEmpty) {
        items.add(
          PopupMenuItem(
            value: 'project_image',
            child: _menuItem(Icons.cast, 'Project image', palette),
          ),
        );
      }
    }

    if (n.nodeType == 'workspace') {
      items.add(
        PopupMenuItem(
          value: 'rename',
          child: _menuItem(Icons.text_fields, 'Rename', palette),
        ),
      );
      items.add(
        PopupMenuItem(
          value: 'pick_color',
          child: _menuItem(Icons.palette, 'Pick Color', palette),
        ),
      );
    }

    if (n.nodeType == 'note') {
      items.add(
        PopupMenuItem(
          value: 'edit',
          child: _menuItem(Icons.edit_outlined, 'Edit Content', palette),
        ),
      );

      // Font size sub-items
      items.add(const PopupMenuDivider());
      for (final entry in [
        ('font_small', 'Small (10)', 10.0),
        ('font_normal', 'Normal (12)', 12.0),
        ('font_large', 'Large (16)', 16.0),
      ]) {
        final isActive = (currentFontSize - entry.$3).abs() < 0.5;
        items.add(
          PopupMenuItem(
            value: entry.$1,
            child: Row(
              children: [
                SizedBox(
                  width: 16,
                  child: isActive
                      ? Icon(
                          Icons.check,
                          size: 14,
                          color: palette.uiFloatingText,
                        )
                      : null,
                ),
                const SizedBox(width: 4),
                Text(
                  entry.$2,
                  style: TextStyle(fontSize: 12, color: palette.uiFloatingText),
                ),
              ],
            ),
          ),
        );
      }
    }

    if (n.nodeType == 'entity') {
      items.add(
        PopupMenuItem(
          value: 'edit',
          child: _menuItem(Icons.edit_outlined, 'Edit Content', palette),
        ),
      );
    }

    // --- Mobile-only move/resize (workspaces use edge handles instead). ---
    if (_isTouchDevice && n.nodeType != 'workspace') {
      if (items.isNotEmpty) items.add(const PopupMenuDivider());
      items.add(
        PopupMenuItem(
          value: 'mobile_move',
          child: _menuItem(Icons.open_with, 'Move', palette),
        ),
      );
      items.add(
        PopupMenuItem(
          value: 'mobile_resize',
          child: _menuItem(Icons.aspect_ratio, 'Resize', palette),
        ),
      );
    }

    // --- Divider + common items ---
    if (items.isNotEmpty) items.add(const PopupMenuDivider());

    items.addAll([
      PopupMenuItem(
        value: 'connect',
        child: _menuItem(Icons.linear_scale, 'Connect to...', palette),
      ),
      PopupMenuItem(
        value: 'duplicate',
        child: _menuItem(Icons.copy_outlined, 'Duplicate', palette),
      ),
      const PopupMenuDivider(),
      PopupMenuItem(
        value: 'delete',
        child: _menuItem(Icons.delete_outline, 'Delete', palette, danger: true),
      ),
    ]);

    final pos = globalPos ?? Offset(n.x, n.y);
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(pos.dx, pos.dy, pos.dx + 1, pos.dy + 1),
      items: items,
      color: palette.uiFloatingBg,
    ).then((value) {
      if (!mounted) return;
      switch (value) {
        case 'inspect':
          if (n.entityId != null) widget.onOpenEntity?.call(n.entityId!);
        case 'edit':
          if (context.mounted) _showEditContentDialog(context);
        case 'rename':
          if (n.nodeType == 'workspace') {
            if (context.mounted) _showRenameDialog(context, n);
          } else {
            setState(() => _editingLabel = true);
          }
        case 'pick_color':
          if (context.mounted) _showColorPickerDialog(context, n);
        case 'set_image':
          if (context.mounted) _pickImageForNode(context);
        case 'project_image':
          if (context.mounted) _projectImageNode(context);
        case 'connect':
          widget.notifier.startConnecting(n.id);
        case 'duplicate':
          widget.notifier.duplicateNode(n.id);
        case 'delete':
          widget.notifier.deleteNode(n.id);
        case 'font_small':
          widget.notifier.updateNodeStyle(n.id, {'fontSize': 10});
        case 'font_normal':
          widget.notifier.updateNodeStyle(n.id, {'fontSize': 12});
        case 'font_large':
          widget.notifier.updateNodeStyle(n.id, {'fontSize': 16});
        case 'mobile_move':
          _enterMobileMode(move: true);
        case 'mobile_resize':
          _enterMobileMode(move: false);
        default:
          break;
      }
    });
  }

  Widget _menuItem(
    IconData icon,
    String label,
    DmToolColors palette, {
    bool danger = false,
  }) {
    return Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: danger ? Colors.red[300] : palette.uiFloatingText,
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: danger ? Colors.red[300] : palette.uiFloatingText,
          ),
        ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Dialogs
  // -------------------------------------------------------------------------

  void _showEditContentDialog(BuildContext context) {
    final palette = widget.palette;
    final titleCtrl = TextEditingController(text: widget.node.label);
    final contentCtrl = TextEditingController(text: widget.node.content);
    showDialog<void>(
      context: context,
      builder: (ctx) => DisposeOnUnmount(
        owned: [titleCtrl, contentCtrl],
        child: ReadingText(child: AlertDialog(
        backgroundColor: palette.uiFloatingBg,
        title: Text(
          L10n.of(context)!.mindMapEditNote,
          style: TextStyle(color: palette.uiFloatingText, fontSize: 14),
        ),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                style: TextStyle(fontSize: 12, color: palette.uiFloatingText),
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderSide: BorderSide(color: palette.uiFloatingBorder),
                  ),
                  hintText: L10n.of(context)!.mindMapTitleHint,
                  hintStyle: TextStyle(
                    color: palette.uiFloatingText.withValues(alpha: 0.4),
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: contentCtrl,
                maxLines: 8,
                style: TextStyle(fontSize: 12, color: palette.uiFloatingText),
                decoration: InputDecoration(
                  border: OutlineInputBorder(
                    borderSide: BorderSide(color: palette.uiFloatingBorder),
                  ),
                  hintText: L10n.of(context)!.mindMapContentHint,
                  hintStyle: TextStyle(
                    color: palette.uiFloatingText.withValues(alpha: 0.4),
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              L10n.of(context)!.btnCancel,
              style: TextStyle(color: palette.uiFloatingText),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              widget.notifier.updateNodeLabel(
                widget.node.id,
                titleCtrl.text,
              );
              widget.notifier.updateNodeContent(
                widget.node.id,
                contentCtrl.text,
              );
              Navigator.pop(ctx);
            },
            child: Text(L10n.of(context)!.btnSave),
          ),
        ],
      )),
      ),
    );
  }

  void _showRenameDialog(BuildContext context, MindMapNode n) {
    final palette = widget.palette;
    final ctrl = TextEditingController(text: n.label);
    showDialog<void>(
      context: context,
      builder: (ctx) => DisposeOnUnmount(
        owned: [ctrl],
        child: ReadingText(child: AlertDialog(
        backgroundColor: palette.uiFloatingBg,
        title: Text(
          L10n.of(context)!.sessionRename,
          style: TextStyle(color: palette.uiFloatingText, fontSize: 14),
        ),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(fontSize: 12, color: palette.uiFloatingText),
          decoration: InputDecoration(
            border: OutlineInputBorder(
              borderSide: BorderSide(color: palette.uiFloatingBorder),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              L10n.of(context)!.btnCancel,
              style: TextStyle(color: palette.uiFloatingText),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              widget.notifier.updateNodeLabel(n.id, ctrl.text);
              Navigator.pop(ctx);
            },
            child: Text(L10n.of(context)!.btnSave),
          ),
        ],
      )),
      ),
    );
  }

  void _showColorPickerDialog(BuildContext context, MindMapNode n) {
    final palette = widget.palette;
    final colors = [
      '#42a5f5',
      '#ef5350',
      '#66bb6a',
      '#ffa726',
      '#ab47bc',
      '#26c6da',
      '#ec407a',
      '#8d6e63',
      '#78909c',
      '#ffee58',
    ];
    showDialog<void>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        backgroundColor: palette.uiFloatingBg,
        title: Text(
          L10n.of(context)!.pickColor,
          style: TextStyle(color: palette.uiFloatingText, fontSize: 14),
        ),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: colors.map((hex) {
            final c = Color(int.parse(hex.replaceAll('#', 'FF'), radix: 16));
            return GestureDetector(
              onTap: () {
                widget.notifier.updateWorkspaceColor(n.id, hex);
                Navigator.pop(ctx);
              },
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: c,
                  shape: BoxShape.circle,
                  border: n.color == hex
                      ? Border.all(color: Colors.white, width: 2)
                      : null,
                ),
              ),
            );
          }).toList(),
        ),
      )),
    );
  }

  Future<void> _pickImageForNode(BuildContext context) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );
      if (!mounted) return;
      if (result == null || result.files.isEmpty) return;
      final path = result.files.first.path;
      if (path == null) return;

      final oldRef = widget.node.imageUrl;
      // Buluta yükleme yok — dosya dünyanın `media/` klasörüne kopyalanır.
      final localPath = await localizeMapImage(ref.read, path);
      if (!mounted) return;
      widget.notifier.updateNodeImageUrl(widget.node.id, localPath);
      // Replaced an earlier cloud image → best-effort orphan cleanup.
      unawaited(cleanupMapImageRef(
        ref.read,
        removedRef: oldRef,
        flushPrefix: 'settings:',
      ));
    } catch (_) {}
  }

  /// Projects this image node to the player screen. A still-local image is
  /// put into the world's cloud media first so remote players resolve it;
  /// the returned ref is used for this projection only.
  Future<void> _projectImageNode(BuildContext context) async {
    final initial = widget.node.imageUrl;
    if (initial == null || initial.isEmpty) return;
    var url = initial;
    final imageLabel = L10n.of(context)!.lblImage;
    try {
      // İçerik ref'i projeksiyona özel — node'a yazılmaz.
      url = await projectableMapImage(ref.read, url);
      if (!mounted) return;
    } catch (_) {}
    ref.read(projectionControllerProvider.notifier).addItem(
          ProjectionItemBuilders.image(
            label: widget.node.label.isEmpty ? imageLabel : widget.node.label,
            filePaths: [url],
          ),
          setActive: true,
        );
    if (context.mounted) showProjectedSnack(context, ref);
  }

  // -------------------------------------------------------------------------
  // Corner resize handles
  // -------------------------------------------------------------------------

  // Initial node center when resize started.
  Offset? _posAtResizeStart;

  Widget _buildCornerHandle(String corner, DmToolColors palette) {
    // Hit area — ekran pikseli. Tuvalin ölçeğine bölünüyor ki uzaklaşınca
    // tutamaç küçülmesin. Kutu düğümün **içinde**, köşeye yaslı: düğümün
    // kutusu (`RepaintBoundary` dahil) kendi sınırı dışını hit-test etmiyor,
    // köşeye ortalanmış eski kutunun yalnız iç çeyreği tutulabiliyordu.
    final double hitScreen = _isTouchDevice ? 44.0 : 24.0;
    final (
      double? left,
      double? right,
      double? top,
      double? bottom,
      Alignment align,
    ) = switch (corner) {
      'tl' => (0.0, null, 0.0, null, Alignment.topLeft),
      'tr' => (null, 0.0, 0.0, null, Alignment.topRight),
      'bl' => (0.0, null, null, 0.0, Alignment.bottomLeft),
      _ /* br */ => (null, 0.0, null, 0.0, Alignment.bottomRight),
    };
    final cursor = switch (corner) {
      'tl' || 'br' => SystemMouseCursors.resizeUpLeftDownRight,
      _ => SystemMouseCursors.resizeUpRightDownLeft,
    };

    return ValueListenableBuilder(
      valueListenable: widget.notifier.viewTransform,
      builder: (context, vt, child) {
        final n = widget.node;
        // Dört köşe düğümü tamamen kaplamasın — gövde sürüklenebilir kalsın.
        final hit = (hitScreen / vt.scale)
            .clamp(0.0, (n.width < n.height ? n.width : n.height) / 3);
        final hs = 10.0 / vt.scale; // visual handle size
        return Positioned(
          left: left,
          right: right,
          top: top,
          bottom: bottom,
          width: hit,
          height: hit,
          child: _cornerHandleGesture(
            corner,
            cursor,
            Align(
              alignment: align,
              child: Container(
                width: hs,
                height: hs,
                decoration: BoxDecoration(
                  color: palette.tabIndicator,
                  borderRadius: BorderRadius.circular(2 / vt.scale),
                  border: Border.all(
                    color: palette.canvasBg,
                    width: 1 / vt.scale,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _cornerHandleGesture(
    String corner,
    MouseCursor cursor,
    Widget handle,
  ) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (d) {
        _resizeStart = d.globalPosition;
        _sizeAtResizeStart = Size(widget.node.width, widget.node.height);
        _posAtResizeStart = Offset(widget.node.x, widget.node.y);
        _resizeCorner = corner;
      },
      onPanUpdate: (d) => _onCornerResizeUpdate(d),
      onPanEnd: (_) {
        _resizeStart = null;
        _sizeAtResizeStart = null;
        _posAtResizeStart = null;
        _resizeCorner = null;
        widget.notifier.commitSizeOverride(widget.node.id);
        if (_mobileResizeMode) _exitMobileMode();
      },
      child: MouseRegion(
        cursor: cursor,
        child: SizedBox.expand(child: handle),
      ),
    );
  }

  String? _resizeCorner;

  void _onCornerResizeUpdate(DragUpdateDetails d) {
    if (_resizeStart == null ||
        _sizeAtResizeStart == null ||
        _posAtResizeStart == null ||
        _resizeCorner == null) {
      return;
    }

    final scale = widget.notifier.viewTransform.value.scale;
    final delta = (d.globalPosition - _resizeStart!) / scale;
    final w0 = _sizeAtResizeStart!.width;
    final h0 = _sizeAtResizeStart!.height;
    final cx0 = _posAtResizeStart!.dx;
    final cy0 = _posAtResizeStart!.dy;
    // Original bounds (fixed corner positions)
    final left0 = cx0 - w0 / 2;
    final top0 = cy0 - h0 / 2;
    final right0 = cx0 + w0 / 2;
    final bottom0 = cy0 + h0 / 2;

    late double newW, newH;

    switch (_resizeCorner!) {
      case 'br': // top-left fixed
        newW = (w0 + delta.dx).clamp(150.0, 2000.0);
        newH = (h0 + delta.dy).clamp(80.0, 2000.0);
      case 'bl': // top-right fixed
        newW = (w0 - delta.dx).clamp(150.0, 2000.0);
        newH = (h0 + delta.dy).clamp(80.0, 2000.0);
      case 'tr': // bottom-left fixed
        newW = (w0 + delta.dx).clamp(150.0, 2000.0);
        newH = (h0 - delta.dy).clamp(80.0, 2000.0);
      case 'tl': // bottom-right fixed
        newW = (w0 - delta.dx).clamp(150.0, 2000.0);
        newH = (h0 - delta.dy).clamp(80.0, 2000.0);
    }

    late double newCx, newCy;
    switch (_resizeCorner!) {
      case 'br':
        newCx = left0 + newW / 2;
        newCy = top0 + newH / 2;
      case 'bl':
        newCx = right0 - newW / 2;
        newCy = top0 + newH / 2;
      case 'tr':
        newCx = left0 + newW / 2;
        newCy = bottom0 - newH / 2;
      case 'tl':
        newCx = right0 - newW / 2;
        newCy = bottom0 - newH / 2;
    }

    widget.notifier.updateSizeOverride(
      widget.node.id,
      Offset(newCx, newCy),
      Size(newW, newH),
    );
  }
}

/// Shared "Delete Connection" context menu. Used by the canvas and by the
/// workspace overlay — the overlay otherwise swallows right-clicks over edges.
void showMindMapEdgeMenu(
  BuildContext context,
  Offset globalPos,
  String edgeId,
  MindMapNotifier notifier,
  DmToolColors palette,
) {
  showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(
      globalPos.dx,
      globalPos.dy,
      globalPos.dx + 1,
      globalPos.dy + 1,
    ),
    color: palette.uiFloatingBg,
    items: [
      PopupMenuItem(
        value: 'delete',
        child: Row(
          children: [
            Icon(Icons.delete_outline, size: 16, color: Colors.red[300]),
            const SizedBox(width: 8),
            Text(L10n.of(context)!.mindMapDeleteConnection,
                style: TextStyle(color: Colors.red[300], fontSize: 13)),
          ],
        ),
      ),
    ],
  ).then((value) {
    if (value == 'delete') {
      notifier.deleteEdge(edgeId);
    }
  });
}
