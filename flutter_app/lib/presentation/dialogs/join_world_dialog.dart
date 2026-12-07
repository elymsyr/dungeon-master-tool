import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/providers/campaign_provider.dart';
import '../../application/providers/online_worlds_provider.dart';
import '../../application/providers/world_join_provider.dart';
import '../../application/providers/account_gate.dart';
import '../../application/services/world_join_service.dart'
    show WorldIdCollisionException;
import '../../core/utils/error_format.dart';
import '../../data/network/no_op_world_membership_service.dart';
import '../../application/providers/world_membership_provider.dart';
import '../l10n/app_localizations.dart';
import '../theme/dm_tool_colors.dart';
import '../widgets/account_gated_surface.dart';

/// "Join with code" dialog. 8 karakter base32 (ambigous-free) kodu kabul eder.
class JoinWorldDialog extends ConsumerStatefulWidget {
  const JoinWorldDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (_) => const JoinWorldDialog(),
    );
  }

  @override
  ConsumerState<JoinWorldDialog> createState() => _JoinWorldDialogState();
}

class _JoinWorldDialogState extends ConsumerState<JoinWorldDialog> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _ctrl.text.trim().toUpperCase();
    if (code.length != 8) {
      setState(() => _error = 'Code must be 8 characters');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final svc = ref.read(worldJoinServiceProvider);
      final res = await svc.joinWithCode(code);
      if (res.pending) {
        if (!mounted) return;
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(L10n.of(context)!.joinRequestSent(res.worldName))));
        return;
      }
      ref.read(onlineWorldIdsProvider.notifier).add(res.worldId);
      // Hub listesini ve metadata cache'lerini invalidate et.
      ref.invalidate(campaignInfoListProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(L10n.of(context)!.joinWorldJoined(res.worldName))),
      );
    } catch (e) {
      setState(() {
        _error = _humanize(e);
        _busy = false;
      });
    }
  }

  String _humanize(Object e) {
    if (isOfflineError(e)) return formatError(e);
    if (e is WorldIdCollisionException) {
      return L10n.of(context)!.joinWorldIdCollision;
    }
    final s = e.toString();
    if (s.contains('P0002') || s.contains('invite not found')) {
      return 'Invite code not found';
    }
    if (s.contains('P0003') || s.contains('exhausted')) {
      return 'Invite has no uses left';
    }
    if (s.contains('P0004') || s.contains('expired')) {
      return 'Invite expired';
    }
    if (s.contains('P0005') || s.contains('join request limit')) {
      return L10n.of(context)!.joinRequestFailed;
    }
    return 'Failed to join: $s';
  }

  @override
  Widget build(BuildContext context) {
    final palette = Theme.of(context).extension<DmToolColors>()!;
    // O2: the no-op service is picked when the build is unconfigured, so this
    // caught an offline *build* and let a guest through to a code field whose
    // RPC has no session to run under.
    final access = ref.watch(surfaceAccessProvider(AppSurface.worldSharing));
    final offline = access != SurfaceAccess.open ||
        ref.watch(worldMembershipServiceProvider) is NoOpWorldMembershipService;

    return AlertDialog(
      title: Text(L10n.of(context)!.joinWorldTitle),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (access == SurfaceAccess.signInRequired)
              SignInRequiredNotice(
                  message: L10n.of(context)!.accountRequiredWorldSharing)
            else if (offline)
              Text(
                L10n.of(context)!.onlineRequiresSignIn,
                style: TextStyle(
                  fontSize: 12,
                  color: palette.sidebarLabelSecondary,
                ),
              )
            else ...[
              Text(
                L10n.of(context)!.joinWorldEnterCode,
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _ctrl,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                maxLength: 8,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 22,
                  letterSpacing: 6,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(
                    RegExp(r'[A-HJ-NP-Z2-9a-hj-np-z]'),
                  ),
                  UpperCaseTextFormatter(),
                ],
                decoration: InputDecoration(
                  hintText: 'XXXXXXXX',
                  errorText: _error,
                  counterText: '',
                ),
                onSubmitted: (_) => _submit(),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: Text(L10n.of(context)!.btnCancel),
        ),
        FilledButton.icon(
          onPressed: _busy || offline ? null : _submit,
          icon: _busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.login, size: 16),
          label: Text(L10n.of(context)!.worldsBtnJoin),
        ),
      ],
    );
  }
}

/// TextField input formatter — küçük harf girince büyütür.
class UpperCaseTextFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    return newValue.copyWith(text: newValue.text.toUpperCase());
  }
}
