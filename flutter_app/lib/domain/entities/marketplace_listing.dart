import 'package:flutter/foundation.dart';

/// Immutable snapshot row from `marketplace_listings`. Once published, only
/// `downloadCount` may mutate (enforced by the DB trigger). Each publish is
/// an independent row — there is no lineage or supersede relationship.
@immutable
class MarketplaceListing {
  const MarketplaceListing({
    required this.id,
    required this.ownerId,
    required this.itemType,
    required this.title,
    this.description,
    this.language,
    this.tags = const <String>[],
    this.changelog,
    required this.contentHash,
    required this.payloadPath,
    this.sizeBytes = 0,
    this.downloadCount = 0,
    required this.createdAt,
    this.ownerUsername,
    this.coverImageB64,
    this.templateName,
    this.contentSummary,
    this.contentRating = 'all',
    this.unlisted = false,
  });

  final String id;
  final String ownerId;

  /// 'world' | 'template' | 'package' | 'character'
  final String itemType;

  final String title;
  final String? description;
  final String? language;
  final List<String> tags;
  final String? changelog;

  final String contentHash;
  final String payloadPath;
  final int sizeBytes;
  final int downloadCount;
  final DateTime createdAt;

  /// Joined from `profiles.username` for marketplace browse / preview UI.
  /// Null when fetched without the join.
  final String? ownerUsername;

  /// Base64-encoded banner/cover image bytes captured at publish time.
  /// Rendered directly by the marketplace cards so browse lists get a
  /// preview without extra fetches. Null when the local item had no cover.
  final String? coverImageB64;

  /// Template (world_schema) name captured at publish time. Shown on the
  /// marketplace card subtitle. Null for items without a schema (characters)
  /// or for listings published before this field existed.
  final String? templateName;

  /// Per-category entity counts + capped name lists captured at publish time
  /// (see `buildListingContentSummary`). Drives the preview dialog's contents
  /// breakdown without downloading the payload. Null when unavailable.
  final Map<String, dynamic>? contentSummary;

  /// Content rating captured at publish time. 'all' = safe for everyone,
  /// 'mature' = contains adult themes (18+).
  final String contentRating;

  /// Yalnız linkle paylaşılan snapshot (migration 134): mağazada görünmez.
  final bool unlisted;

  MarketplaceListing copyWith({
    int? downloadCount,
    String? ownerUsername,
  }) {
    return MarketplaceListing(
      id: id,
      ownerId: ownerId,
      itemType: itemType,
      title: title,
      description: description,
      language: language,
      tags: tags,
      changelog: changelog,
      contentHash: contentHash,
      payloadPath: payloadPath,
      sizeBytes: sizeBytes,
      downloadCount: downloadCount ?? this.downloadCount,
      createdAt: createdAt,
      ownerUsername: ownerUsername ?? this.ownerUsername,
      coverImageB64: coverImageB64,
      templateName: templateName,
      contentSummary: contentSummary,
      contentRating: contentRating,
      unlisted: unlisted,
    );
  }
}
