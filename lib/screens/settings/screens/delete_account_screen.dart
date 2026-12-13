import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/services/api_service.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../data/settings_api.dart';
import '../../../core/widgets/movezo_dialog.dart';
import '../../../core/constants/design_metrics.dart';

/// DP-24: request account deletion (app-store and DPDP requirement). The
/// request goes to the team for review; an open one is shown instead of the
/// form.
class DeleteAccountScreen extends StatefulWidget {
  const DeleteAccountScreen({super.key, this.api});
  final SettingsApi? api;

  @override
  State<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends State<DeleteAccountScreen> {
  late final SettingsApi _api = widget.api ?? SettingsApi();
  final _reason = TextEditingController();
  bool _understood = false;
  bool _sending = false;
  String? _error;
  AccountDeletionRequest? _open;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadRequests();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _loadRequests() async {
    try {
      final requests = await _api.deletionRequests();
      if (!mounted) return;
      setState(() {
        _open = requests.where((r) => r.isOpen).firstOrNull;
        _loading = false;
      });
    } catch (_) {
      // Without the list the form still shows; the server rejects a
      // duplicate request with its own message.
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    final reason = _reason.text.trim();
    if (reason.length < 5) {
      setState(() => _error = 'delete_account_reason_short');
      return;
    }
    if (!_understood) {
      setState(() => _error = 'delete_account_confirm_required');
      return;
    }
    final confirmed = await showMovezoDialog<bool>(
      context,
      title: 'delete_account_confirm_title'.tr(),
      message: 'delete_account_confirm_body'.tr(),
      actions: [
        MovezoDialogAction(label: 'cancel'.tr(), value: false),
        MovezoDialogAction(
          key: const ValueKey('delete-account-confirm'),
          label: 'delete_account_submit'.tr(),
          value: true,
          primary: true,
        ),
      ],
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await _api.requestDeletion(reason);
      if (!mounted) return;
      setState(() {
        _sending = false;
        _open = AccountDeletionRequest(
          id: '',
          status: 'pending',
          createdAt: DateTime.now(),
        );
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = error.message.isEmpty
            ? 'delete_account_failed'
            : error.message;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _sending = false;
          _error = 'delete_account_failed';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: colorbackground,
    appBar: const CommonAppBar(title: 'delete_account'),
    body: _loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.fromLTRB(25, 12, 25, 32),
            children: [
              _Info(
                icon: Icons.warning_amber_rounded,
                color: Colors.red.shade700,
                background: themed(0xFFFDECEC),
                title: 'delete_account_what_title',
                body: 'delete_account_what_body',
              ),
              const SizedBox(height: 12),
              _Info(
                icon: Icons.shield_outlined,
                color: colorsecondary,
                background: themed(0xFFEAF0FF),
                title: 'delete_account_rights_title',
                body: 'delete_account_rights_body',
              ),
              const SizedBox(height: 18),
              if (_open case final request?)
                _Info(
                  key: const ValueKey('delete-account-requested'),
                  icon: Icons.hourglass_top_rounded,
                  color: Colors.orange.shade800,
                  background: themed(0xFFFFF4E5),
                  title: 'delete_account_requested_title',
                  body: 'delete_account_requested_body',
                  bodyArgs: [
                    request.createdAt == null
                        ? '—'
                        : DateFormat('dd MMM yyyy').format(request.createdAt!),
                  ],
                )
              else ...[
                AppLocalizedText(
                  'delete_account_reason'.tr(),
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w600,
                    color: colorregulartext,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const ValueKey('delete-account-reason'),
                  controller: _reason,
                  maxLines: 4,
                  maxLength: 2000,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    color: colorregulartext,
                  ),
                  decoration: InputDecoration(
                    hintText: 'delete_account_reason_hint'.tr(),
                    errorText: _error == 'delete_account_reason_short'
                        ? _error!.tr()
                        : null,
                  ),
                ),
                CheckboxListTile(
                  key: const ValueKey('delete-account-understood'),
                  value: _understood,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  onChanged: (value) => setState(() {
                    _understood = value ?? false;
                    _error = null;
                  }),
                  title: AppLocalizedText(
                    'delete_account_understand'.tr(),
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular + 1,
                      color: colorregulartext,
                    ),
                  ),
                ),
                if (_error != null &&
                    _error != 'delete_account_reason_short') ...[
                  AppLocalizedText(
                    _error!.tr(),
                    style: TextStyle(fontSize: Fonts.sizeRegular, color: error),
                  ),
                  const SizedBox(height: 10),
                ],
                FilledButton(
                  key: const ValueKey('delete-account-submit'),
                  onPressed: _sending ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.red.shade700,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(46),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(
                        DesignMetrics.buttonRadius,
                      ),
                    ),
                  ),
                  child: _sending
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : AppLocalizedText('delete_account_submit'.tr()),
                ),
              ],
            ],
          ),
  );
}

class _Info extends StatelessWidget {
  const _Info({
    super.key,
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.body,
    this.bodyArgs = const [],
  });
  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String body;
  final List<String> bodyArgs;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppLocalizedText(
                title.tr(),
                style: TextStyle(
                  fontSize: Fonts.sizeBold,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
              const SizedBox(height: 4),
              AppLocalizedText(
                body.tr(args: bodyArgs),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular + 0.5,
                  height: 1.45,
                  color: colorRegularSubText,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
