// Ability scores of a new character in the Rulebook and Gallery layouts.
// Every value is one tap: the array lies open in each row, bought scores have
// minus and plus, and the background bonus is a second row of taps.
import 'package:flutter/material.dart';

import '../../../application/character_creation/ability_score_method.dart';
import '../../l10n/app_localizations.dart';
import '../../theme/dm_tool_colors.dart';
import 'kit.dart';
import 'option_row.dart';

String abilityMethodLabel(L10n l10n, AbilityScoreMethod m) => switch (m) {
  AbilityScoreMethod.standardArray => l10n.abilityMethodArray,
  AbilityScoreMethod.pointBuy => l10n.abilityMethodPoints,
  AbilityScoreMethod.random => l10n.abilityMethodDice,
  AbilityScoreMethod.manual => l10n.abilityMethodManual,
};

class AbilityPick extends StatelessWidget {
  const AbilityPick({
    super.key,
    required this.method,
    required this.base,
    required this.bonus,
    required this.onMethod,
    required this.onBase,
    required this.onBonus,
    required this.onRoll,
    required this.pointsSpent,
    required this.modifierOf,
  });
  final AbilityScoreMethod method;
  final Map<String, int> base, bonus;
  final ValueChanged<AbilityScoreMethod> onMethod;
  final void Function(String key, int value) onBase, onBonus;
  final VoidCallback onRoll;

  /// Negative when a score lies outside the buyable range.
  final int pointsSpent;
  final int Function(int score) modifierOf;

  int get _bonusTotal => bonus.values.fold(0, (a, b) => a + b);

  @override
  Widget build(BuildContext context) {
    final p = paletteOf(context);
    final l10n = L10n.of(context)!;
    final over = pointsSpent < 0 || pointsSpent > kPointBuyBudget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StyledTabs<AbilityScoreMethod>(
          tabs: [
            for (final m in AbilityScoreMethod.values)
              (m, abilityMethodLabel(l10n, m)),
          ],
          current: method,
          onSelect: (m) {
            if (m != method) onMethod(m);
          },
        ),
        const SizedBox(height: 12),
        switch (method) {
          AbilityScoreMethod.standardArray => Text(
            l10n.wizardStandardArrayHint,
            style: hintStyle(p, 13),
          ),
          AbilityScoreMethod.pointBuy => Text(
            l10n.wizardPointsSpent(
              pointsSpent < 0 ? '—' : '$pointsSpent',
              '$kPointBuyBudget',
            ),
            style: headStyle(p, 13).copyWith(color: over ? p.dangerInk : null),
          ),
          AbilityScoreMethod.random => Row(
            children: [
              StyledSoftButton(
                icon: Icons.casino_outlined,
                label: l10n.wizardRoll4d6,
                onTap: onRoll,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(l10n.wizardRerollHint, style: hintStyle(p, 13)),
              ),
            ],
          ),
          AbilityScoreMethod.manual => const SizedBox.shrink(),
        },
        const SizedBox(height: 8),
        for (final k in kAbilityKeys) _row(p, k),
        const SizedBox(height: 20),
        StepHeading(
          l10n.wizardBackgroundAsi('$_bonusTotal'),
          trailing: _bonusTotal == 0
              ? null
              : TextButton(
                  onPressed: () {
                    for (final k in kAbilityKeys) {
                      onBonus(k, 0);
                    }
                  },
                  child: Text(l10n.btnReset),
                ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (final (i, k) in kAbilityKeys.indexed) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(child: _bonusCell(p, k)),
            ],
          ],
        ),
      ],
    );
  }

  Widget _row(DmToolColors p, String k) {
    final v = base[k] ?? 10, total = v + (bonus[k] ?? 0);
    final mod = modifierOf(total);
    final array = method == AbilityScoreMethod.standardArray;
    final (lo, hi) = switch (method) {
      AbilityScoreMethod.pointBuy => (8, 15),
      AbilityScoreMethod.random => (3, 18),
      _ => (3, 20),
    };
    return Container(
      constraints: const BoxConstraints(minHeight: 56),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: p.sidebarDivider)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 46,
            child: Text(
              k,
              style: TextStyle(
                fontFamily: p.headingFont,
                fontSize: p.isBook ? 18 : 15,
                fontWeight: FontWeight.bold,
                color: p.isBook ? p.headInk : p.tabActiveText,
              ),
            ),
          ),
          Expanded(
            child: array
                ? Row(
                    children: [
                      for (final x in kStandardArray)
                        Expanded(child: _arrayValue(p, k, x, v)),
                    ],
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _step(p, Icons.remove, v > lo, () => onBase(k, v - 1)),
                      SizedBox(
                        width: 62,
                        child: Text(
                          '$v',
                          textAlign: TextAlign.center,
                          style: _number(p, p.isBook ? 26 : 22),
                        ),
                      ),
                      _step(p, Icons.add, v < hi, () => onBase(k, v + 1)),
                    ],
                  ),
          ),
          SizedBox(
            width: 62,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  mod < 0 ? '−${-mod}' : '+$mod',
                  style: _number(p, p.isBook ? 22 : 19),
                ),
                Text('$total', style: hintStyle(p, 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  TextStyle _number(DmToolColors p, double size) => TextStyle(
    fontFamily: p.headingFont,
    fontSize: size,
    height: 1.1,
    fontWeight: FontWeight.bold,
    color: p.tabActiveText,
  );

  Widget _arrayValue(DmToolColors p, String k, int x, int current) {
    final on = x == current;
    final taken = !on && base.entries.any((e) => e.key != k && e.value == x);
    final fill = p.isBook ? p.headInk : p.tabActiveText;
    return InkWell(
      onTap: on ? null : () => onBase(k, x),
      borderRadius: p.r(8),
      child: Container(
        height: 42,
        margin: const EdgeInsets.symmetric(horizontal: 1.5, vertical: 6),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? fill : null,
          borderRadius: p.r(8),
        ),
        child: Text(
          '$x',
          style: TextStyle(
            fontFamily: p.headingFont,
            fontSize: p.isBook ? 18 : 15,
            fontWeight: on ? FontWeight.bold : FontWeight.normal,
            color: on
                ? p.canvasBg
                : p.tabActiveText.withValues(alpha: taken ? 0.38 : 0.85),
          ),
        ),
      ),
    );
  }

  Widget _step(DmToolColors p, IconData icon, bool on, VoidCallback tap) =>
      IconButton(
        icon: Icon(icon, size: 20),
        onPressed: on ? tap : null,
        style: IconButton.styleFrom(
          foregroundColor: p.tabActiveText,
          minimumSize: const Size(44, 44),
          backgroundColor: p.isGallery ? p.featureCardBg : null,
          side: p.isBook ? BorderSide(color: p.sidebarDivider) : null,
          shape: RoundedRectangleBorder(borderRadius: p.r(10)),
        ),
      );

  /// A tap goes +0, +1, +2 as far as the three points last.
  Widget _bonusCell(DmToolColors p, String k) {
    final v = bonus[k] ?? 0;
    final canRaise = v < 2 && _bonusTotal < 3;
    final next = canRaise ? v + 1 : 0;
    final on = v > 0;
    return Material(
      color: on
          ? Color.alphaBlend(
              p.featureCardAccent.withValues(alpha: 0.16),
              p.canvasBg,
            )
          : p.isGallery
          ? p.featureCardBg
          : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: p.r(8),
        side: BorderSide(
          color: on
              ? p.accentInk
              : p.isBook
              ? p.sidebarDivider
              : Colors.transparent,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: next == v ? null : () => onBonus(k, next),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Column(
            children: [
              Text(
                '+$v',
                style: _number(p, p.isBook ? 20 : 17).copyWith(
                  color: p.tabActiveText.withValues(
                    alpha: on || canRaise ? 1 : 0.4,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(k, style: hintStyle(p, 12)),
            ],
          ),
        ),
      ),
    );
  }
}
