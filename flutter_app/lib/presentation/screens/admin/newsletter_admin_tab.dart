import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/providers/admin_provider.dart';
import '../../../core/utils/relative_time.dart';
import '../../../data/datasources/remote/admin_users_remote_ds.dart';
import '../../theme/dm_tool_colors.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/styled/reading_text.dart';

/// Admin: bülten aboneleri (116) — liste, adresleri kopyala, aboneyi çıkar.
class NewsletterAdminTab extends ConsumerWidget {
  const NewsletterAdminTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    final l10n = L10n.of(context)!;
    final async = ref.watch(adminNewsletterProvider);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(l10n.hubErrorGeneric('$e'))),
        data: (subs) {
          if (subs.isEmpty) {
            return Center(
              child: Text(l10n.newsletterAdminEmpty,
                  style: TextStyle(color: palette.sidebarLabelSecondary)),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(l10n.newsletterAdminCount(subs.length),
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: palette.tabActiveText)),
                  const Spacer(),
                  TextButton.icon(
                    icon: const Icon(Icons.copy, size: 16),
                    label: Text(l10n.newsletterAdminCopyAll),
                    onPressed: () => Clipboard.setData(ClipboardData(
                        text: subs.map((s) => s.email).join('\n'))),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async => ref.invalidate(adminNewsletterProvider),
                  child: ListView.separated(
                    itemCount: subs.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, i) => _row(context, ref, subs[i], palette),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _row(BuildContext context, WidgetRef ref, NewsletterSubscriber s,
      DmToolColors palette) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: palette.featureCardBg,
        border: Border.all(color: palette.featureCardBorder),
        borderRadius: palette.br,
      ),
      child: Row(
        children: [
          Icon(s.source == 'app' ? Icons.phone_iphone : Icons.language,
              size: 16, color: palette.sidebarLabelSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: SelectableText(s.email,
                style: TextStyle(fontSize: 13, color: palette.tabActiveText)),
          ),
          Text(formatRelative(s.createdAt),
              style: TextStyle(
                  fontSize: 10, color: palette.sidebarLabelSecondary)),
          IconButton(
            icon: Icon(Icons.person_remove_outlined,
                size: 18, color: palette.dangerBtnBg),
            tooltip: L10n.of(context)!.newsletterAdminRemove,
            onPressed: () => _remove(context, ref, s),
          ),
        ],
      ),
    );
  }

  Future<void> _remove(
      BuildContext context, WidgetRef ref, NewsletterSubscriber s) async {
    final l10n = L10n.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => ReadingText(child: AlertDialog(
        title: Text(l10n.newsletterAdminRemove),
        content: Text(s.email),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.btnCancel)),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.btnDelete)),
        ],
      )),
    );
    if (ok != true) return;
    try {
      await ref.read(adminUsersDataSourceProvider).removeNewsletterSubscriber(s.id);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(l10n.hubErrorGeneric('$e'))));
      }
    }
    ref.invalidate(adminNewsletterProvider);
  }
}
