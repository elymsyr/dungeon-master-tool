import 'package:dungeon_master_tool/application/providers/account_gate.dart';
import 'package:dungeon_master_tool/application/providers/marketplace_listing_provider.dart';
import 'package:dungeon_master_tool/application/providers/online_worlds_provider.dart';
import 'package:dungeon_master_tool/data/datasources/remote/marketplace_listings_remote_ds.dart';
import 'package:dungeon_master_tool/domain/entities/marketplace_listing.dart';
import 'package:dungeon_master_tool/presentation/dialogs/share_link_dialog.dart';
import 'package:dungeon_master_tool/presentation/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Notifier extends MarketplaceListingNotifier {
  _Notifier(super.ref, this.calls);
  final List<bool> calls;

  @override
  Future<MarketplaceListing?> publishSnapshot({
    required String itemType,
    required String localId,
    required String title,
    String? description,
    String? language,
    List<String> tags = const [],
    String? changelog,
    String contentRating = 'all',
    bool unlisted = false,
  }) async {
    calls.add(unlisted);
    return MarketplaceListing(
      id: 'l1',
      ownerId: 'u',
      itemType: itemType,
      title: title,
      contentHash: 'h',
      payloadPath: 'p',
      createdAt: DateTime(2027),
      unlisted: unlisted,
    );
  }
}

class _Remote extends MarketplaceListingsRemoteDataSource {
  @override
  Future<String?> upsertShareLink({
    required String itemType,
    required String localId,
    required String listingId,
    bool create = true,
  }) async => '0123456789ab';
}

class _Online extends OnlineWorldIdsNotifier {
  _Online(super.ref, Set<String> ids) {
    state = ids;
  }
}

Future<List<bool>> _share(WidgetTester tester, {required bool online}) async {
  final calls = <bool>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        hasAccountProvider.overrideWithValue(true),
        onlineWorldIdsProvider.overrideWith(
          (ref) => _Online(ref, online ? {'w'} : {}),
        ),
        ownedSnapshotsProvider.overrideWith((ref, key) async => const []),
        marketplaceListingNotifierProvider.overrideWith(
          (ref) => _Notifier(ref, calls),
        ),
        marketplaceListingsRemoteDsProvider.overrideWithValue(_Remote()),
      ],
      child: MaterialApp(
        localizationsDelegates: L10n.localizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Consumer(
          builder: (context, ref, _) => Scaffold(
            body: TextButton(
              onPressed: () => shareItemLink(
                context,
                ref,
                itemType: 'world',
                localId: 'w',
                title: 'World',
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('online, unpublished world gets a link-only snapshot', (t) async {
    final calls = await _share(t, online: true);
    expect(calls, [true]);
    expect(find.textContaining('/w/0123456789ab'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('offline, unpublished world gets no link', (t) async {
    final calls = await _share(t, online: false);
    expect(calls, isEmpty);
    expect(find.textContaining('.dmtz'), findsOneWidget);
  });
}
