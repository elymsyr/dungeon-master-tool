import 'package:dungeon_master_tool/application/providers/supporter_badges_provider.dart';
import 'package:dungeon_master_tool/data/datasources/remote/supporter_badges_remote_ds.dart';
import 'package:dungeon_master_tool/presentation/l10n/app_localizations.dart';
import 'package:dungeon_master_tool/presentation/widgets/supporter_badge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

HeldBadge _held(SupporterTier tier, {bool shown = true}) =>
    (tier: tier, source: BadgeSource.manual, shown: shown);

void main() {
  testWidgets('badge art only for holders, several per user; tap shows the name', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          supporterTiersProvider.overrideWith(
            (ref) async => {
              'gold': [_held(SupporterTier.ultra)],
              'purple': [_held(SupporterTier.mystery)],
              'dev': [
                _held(SupporterTier.stargazer),
                _held(SupporterTier.pathfinder),
                _held(SupporterTier.contributor),
                _held(SupporterTier.herald),
                // Hidden by its owner: never drawn.
                _held(SupporterTier.member, shown: false),
              ],
            },
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: L10n.localizationsDelegates,
          supportedLocales: L10n.supportedLocales,
          home: Scaffold(
            body: Column(
              children: [
                BadgedName('@gold', userId: 'gold'),
                BadgedName('@purple', userId: 'purple'),
                BadgedName('@dev', userId: 'dev'),
                BadgedName('@nobody', userId: 'nobody'),
                BadgedName('group', userId: null),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    final ultra = find.image(const AssetImage('assets/badges/ultra.webp'));
    expect(ultra, findsOneWidget);
    expect(
      find.image(const AssetImage('assets/badges/mystery.webp')),
      findsOneWidget,
    );
    // One user can hold several badges, shown side by side.
    expect(
      find.image(const AssetImage('assets/badges/stargazer.webp')),
      findsOneWidget,
    );
    expect(
      find.image(const AssetImage('assets/badges/contributor.webp')),
      findsOneWidget,
    );
    expect(
      find.image(const AssetImage('assets/badges/pathfinder.webp')),
      findsOneWidget,
    );
    expect(
      find.image(const AssetImage('assets/badges/herald.webp')),
      findsOneWidget,
    );
    expect(
      find.image(const AssetImage('assets/badges/member.webp')),
      findsNothing,
    );
    expect(find.byType(Image), findsNWidgets(6));

    await tester.tap(ultra);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Ultra Mega Supporter'), findsOneWidget);
  });
}
