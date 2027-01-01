import 'package:flutter/material.dart';

import '../../../core/utils/screen_type.dart';
import '../../theme/dm_tool_colors.dart';

/// The battle map's controls in the app's own look: menus like the app's popup
/// menus, floating bars like the world map's, small square-cornered buttons.

DmToolColors _paletteOf(BuildContext context) =>
    Theme.of(context).extension<DmToolColors>()!;

/// Drop-down panels of the battle map bar.
MenuStyle battleMapMenuStyle(DmToolColors palette) => MenuStyle(
  backgroundColor: WidgetStatePropertyAll(palette.uiPopupBg),
  surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
  side: WidgetStatePropertyAll(BorderSide(color: palette.uiPopupBorder)),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: palette.cbr),
  ),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 4)),
);

/// Surface of anything that floats over the map.
class BattleMapFloating extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const BattleMapFloating({
    required this.child,
    this.padding = const EdgeInsets.all(4),
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = _paletteOf(context);
    if (palette.isStyled) {
      return Material(
        color: palette.isBook
            ? palette.canvasBg
            : palette.featureCardBg.withValues(alpha: 0.94),
        shape: RoundedRectangleBorder(
          borderRadius: palette.r(14),
          side: BorderSide(
            color: palette.tabActiveText.withValues(
              alpha: palette.isBook ? 0.5 : 0.12,
            ),
          ),
        ),
        child: Padding(padding: padding, child: child),
      );
    }
    return Material(
      color: palette.uiFloatingBg,
      shape: RoundedRectangleBorder(
        borderRadius: palette.cbr,
        side: BorderSide(color: palette.uiFloatingBorder),
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

/// Sliders and segmented buttons for battle map dialogs; the app theme leaves
/// both at the stock Material look.
ThemeData battleMapDialogTheme(BuildContext context) {
  final palette = _paletteOf(context);
  return Theme.of(context).copyWith(
    sliderTheme: battleMapSliderTheme(palette),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: palette.br),
        ),
        side: WidgetStatePropertyAll(BorderSide(color: palette.sidebarDivider)),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? palette.tabIndicator.withValues(alpha: 0.2)
              : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? palette.tabIndicator
              : palette.tabText,
        ),
      ),
    ),
  );
}

SliderThemeData battleMapSliderTheme(DmToolColors palette) => SliderThemeData(
  trackHeight: 2,
  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
  tickMarkShape: SliderTickMarkShape.noTickMark,
  activeTrackColor: palette.tabIndicator,
  inactiveTrackColor: palette.sidebarDivider,
  thumbColor: palette.tabIndicator,
  overlayColor: palette.tabIndicator.withValues(alpha: 0.2),
);

/// One line of a menu: icon (or checkbox) · label, with an optional second line.
class BattleMapMenuRow extends StatelessWidget {
  final IconData? icon;
  final Widget? leading;
  final String label;
  final String? detail;
  final VoidCallback? onTap;

  const BattleMapMenuRow({
    this.icon,
    this.leading,
    required this.label,
    required this.onTap,
    this.detail,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = _paletteOf(context);
    final color = palette.uiPopupText;
    return InkWell(
      onTap: onTap,
      hoverColor: palette.uiPopupSelected.withValues(alpha: 0.35),
      child: Opacity(
        opacity: onTap == null ? 0.4 : 1,
        child: ConstrainedBox(
          // A finger needs more than a pointer does.
          constraints: BoxConstraints(
            minHeight: isPhone(context) ? 48 : (palette.isStyled ? 42 : 32),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Row(
              children: [
                SizedBox(
                  width: palette.isStyled ? 22 : 18,
                  child:
                      leading ??
                      Icon(icon, size: palette.isStyled ? 20 : 16, color: color),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: palette.isStyled ? 15 : 13,
                          color: color,
                        ),
                      ),
                      if (detail != null)
                        Text(
                          detail!,
                          style: TextStyle(
                            fontSize: palette.isStyled ? 13 : 11,
                            color: color.withValues(
                              alpha: palette.isStyled ? 0.75 : 0.65,
                            ),
                          ),
                        ),
                    ],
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

/// An on/off line, with the app's checkbox.
class BattleMapCheckRow extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const BattleMapCheckRow({
    required this.label,
    required this.value,
    required this.onChanged,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return MergeSemantics(
      child: BattleMapMenuRow(
        label: label,
        onTap: change == null ? null : () => change(!value),
        leading: SizedBox(
          width: 16,
          height: 16,
          child: Checkbox(
            value: value,
            onChanged: change == null ? null : (v) => change(v ?? false),
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
          ),
        ),
      ),
    );
  }
}

/// Small bordered square button: steppers, grid nudges.
class BattleMapSquareButton extends StatelessWidget {
  final IconData icon;
  final String? tooltip;
  final VoidCallback? onPressed;

  const BattleMapSquareButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = _paletteOf(context);
    final size =
        (isPhone(context) ? 28.0 : 24.0) + (palette.isStyled ? 8 : 0);
    final button = Opacity(
      opacity: onPressed == null ? 0.35 : 1,
      child: InkWell(
        onTap: onPressed,
        borderRadius: palette.br,
        child: Container(
          width: size,
          height: size,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          decoration: BoxDecoration(
            border: Border.all(color: palette.sidebarDivider),
            borderRadius: palette.br,
          ),
          child: Icon(
            icon,
            size: palette.isStyled ? 18 : 14,
            color: palette.uiPopupText,
          ),
        ),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

/// A choice or action in a row of them (tool options, diagonal rule).
class BattleMapChip extends StatelessWidget {
  final IconData? icon;
  final String label;
  final bool selected;
  final Color? color;
  final VoidCallback? onTap;

  const BattleMapChip({
    this.icon,
    required this.label,
    required this.selected,
    this.color,
    this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final palette = _paletteOf(context);
    final styled = palette.isStyled;
    final fg = selected
        ? (styled ? inkOn(palette.tabActiveText) : palette.tabIndicator)
        : (color ?? (styled ? palette.tabActiveText : palette.uiFloatingText));
    final face = Container(
      height: styled ? 38 : (isPhone(context) ? 32 : 30),
      padding: EdgeInsets.symmetric(
        horizontal: styled ? 10 : (isPhone(context) ? 6 : 8),
      ),
      decoration: styled
          ? BoxDecoration(
              color: selected ? palette.tabActiveText : null,
              borderRadius: palette.buttonRadius,
            )
          : BoxDecoration(
              color: selected
                  ? palette.tabIndicator.withValues(alpha: 0.2)
                  : null,
              border: Border.all(
                color: selected
                    ? palette.tabIndicator.withValues(alpha: 0.4)
                    : Colors.transparent,
              ),
              borderRadius: palette.br,
            ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: styled ? 18 : 15, color: fg),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: styled ? 14 : 12,
              fontWeight: styled && selected ? FontWeight.bold : null,
              color: fg,
            ),
          ),
        ],
      ),
    );
    return onTap == null
        ? face
        : InkWell(onTap: onTap, borderRadius: palette.br, child: face);
  }
}

/// Fine-tuning most tables never need: folded away until asked for.
class BattleMapAdvanced extends StatefulWidget {
  final String label;
  final List<Widget> children;

  const BattleMapAdvanced({
    required this.label,
    required this.children,
    super.key,
  });

  @override
  State<BattleMapAdvanced> createState() => _BattleMapAdvancedState();
}

class _BattleMapAdvancedState extends State<BattleMapAdvanced> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      BattleMapMenuRow(
        icon: _open ? Icons.expand_less : Icons.expand_more,
        label: widget.label,
        onTap: () => setState(() => _open = !_open),
      ),
      if (_open) ...widget.children,
    ],
  );
}
