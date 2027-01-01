import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:uuid/uuid.dart';

import '../../../domain/entities/marketplace_listing.dart';
import 'marketplace_listings_remote_ds.dart';

/// Şikâyet türleri — `content_reports.target_type` (migration 135).
enum ReportTarget { listing, post, gameListing, message, profile }

const _targetWire = {
  ReportTarget.listing: 'listing',
  ReportTarget.post: 'post',
  ReportTarget.gameListing: 'game_listing',
  ReportTarget.message: 'message',
  ReportTarget.profile: 'profile',
};

const kReportReasons = [
  'sexual',
  'hate',
  'violence',
  'spam',
  'copyright',
  'other',
];

/// Admin panelindeki bir şikâyet satırı.
class ContentReport {
  ContentReport.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        target = _targetWire.entries
            .firstWhere((e) => e.value == j['target_type'],
                orElse: () => _targetWire.entries.last)
            .key,
        targetId = j['target_id'] as String,
        targetUserId = j['target_user_id'] as String?,
        targetName = j['target_name'] as String?,
        reporterName = j['reporter_name'] as String?,
        reason = j['reason'] as String,
        details = j['details'] as String?,
        attachments =
            (j['attachments'] as List?)?.cast<String>() ?? const [],
        status = j['status'] as String,
        createdAt = DateTime.parse(j['created_at'] as String),
        snapshot = (j['snapshot'] as Map?)?.cast<String, dynamic>() ?? const {},
        listing = j['listing'] is Map
            ? MarketplaceListingsRemoteDataSource.fromRow(
                (j['listing'] as Map).cast<String, dynamic>())
            : null;

  final String id;
  final ReportTarget target;
  final String targetId;
  final String? targetUserId;
  final String? targetName;
  final String? reporterName;
  final String reason;
  final String? details;

  /// `report-attachments` bucket yolları.
  final List<String> attachments;
  final String status;
  final DateTime createdAt;

  /// Şikâyet anındaki metin; içerik silinmiş olsa da durur.
  final Map<String, dynamic> snapshot;

  /// Şikâyet bir listing'e aitse ve hâlâ duruyorsa.
  final MarketplaceListing? listing;
}

class ModerationRemoteDataSource {
  SupabaseClient get _client => Supabase.instance.client;

  Future<void> report({
    required ReportTarget target,
    required String targetId,
    required String reason,
    String? details,
    String? ownerId,
    String? title,
    List<Uint8List> images = const [],
  }) async {
    final paths = <String>[];
    if (images.isNotEmpty) {
      final uid = _client.auth.currentUser!.id;
      final bucket = _client.storage.from(_bucket);
      for (final bytes in images) {
        final path = '$uid/${const Uuid().v4()}.png';
        await bucket.uploadBinary(path, bytes,
            fileOptions: const FileOptions(contentType: 'image/png'));
        paths.add(path);
      }
    }
    await _client.rpc('report_content', params: {
      'p_type': _targetWire[target],
      'p_target': targetId,
      'p_reason': reason,
      'p_details': details,
      'p_owner': ownerId,
      'p_title': title,
      'p_attachments': paths,
    });
  }

  /// Admin paneli için kısa ömürlü görüntüleme adresi.
  Future<String> attachmentUrl(String path) =>
      _client.storage.from(_bucket).createSignedUrl(path, 3600);

  static const _bucket = 'report-attachments';

  /// Engellediklerim: userId → kullanıcı adı.
  Future<Map<String, String>> blockedUsers() async {
    final rows = await _client
        .from('user_blocks')
        .select('blocked_id, profiles!user_blocks_blocked_id_fkey(username)')
        .order('created_at', ascending: false);
    return {
      for (final r in rows)
        r['blocked_id'] as String:
            ((r['profiles'] as Map?)?['username'] as String?) ?? '?',
    };
  }

  Future<void> block(String userId) =>
      _client.from('user_blocks').upsert(
        {'blocker_id': _client.auth.currentUser!.id, 'blocked_id': userId},
        ignoreDuplicates: true,
      );

  Future<void> unblock(String userId) => _client
      .from('user_blocks')
      .delete()
      .eq('blocker_id', _client.auth.currentUser!.id)
      .eq('blocked_id', userId);

  Future<List<ContentReport>> adminReports(String? status) async {
    final rows = await _client
        .rpc('admin_list_reports', params: {'p_status': status}) as List;
    return [
      for (final r in rows)
        ContentReport.fromJson((r as Map).cast<String, dynamic>()),
    ];
  }

  Future<void> adminResolve(String reportId, String status) => _client.rpc(
      'admin_resolve_report',
      params: {'p_id': reportId, 'p_status': status});
}
