import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../core/constants/color_constant.dart';
import '../../core/constants/common_app_bar.dart';
import '../../core/constants/common_font.dart';
import '../../core/widgets/app_localized_text.dart';
import '../trip_module/widgets/trip_components.dart';
import 'flex15_provider.dart';

/// Flex 15 (Wait & Save): partner rules, opt in/out, and incident reports.
class Flex15Screen extends StatefulWidget {
  const Flex15Screen({super.key});

  @override
  State<Flex15Screen> createState() => _Flex15ScreenState();
}

class _Flex15ScreenState extends State<Flex15Screen> {
  bool _bagConfirmed = false;
  bool _rulesRead = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final flex = context.read<Flex15Provider>();
      flex.loadRules();
      flex.loadStrikes();
    });
  }

  Future<void> _optIn() async {
    final flex = context.read<Flex15Provider>();
    String version;
    try {
      version = (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      version = '';
    }
    final ok = await flex.acceptRulesAndOptIn(
      twoParcelBagConfirmed: _bagConfirmed,
      appVersion: version,
    );
    if (!mounted) return;
    _snack(
      ok ? 'You are opted in to Flex 15' : flex.error ?? 'Unable to opt in',
    );
  }

  Future<void> _optOut() async {
    final flex = context.read<Flex15Provider>();
    final ok = await flex.optOut();
    if (!mounted) return;
    _snack(
      ok ? 'You are opted out of Flex 15' : flex.error ?? 'Unable to opt out',
    );
  }

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: AppLocalizedText(text)));

  @override
  Widget build(BuildContext context) {
    final flex = context.watch<Flex15Provider>();
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'Flex 15',
        subtitle: 'flex15_screen_subtitle',
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(25, 12, 25, 32),
        children: [
          _card([
            _title('How Flex 15 works'),
            const SizedBox(height: 8),
            // Owner rules of 28 Nov 2026: normal fare for the customer, no
            // saving; Rs 15 wait pay only after a full 15 minutes with no
            // second order.
            for (final line in [
              'flex15_rule_customer'.tr(),
              'flex15_rule_fare'.tr(),
              'flex15_rule_wait_pay'.tr(),
              'flex15_rule_orders'.tr(),
              'flex15_rule_cancel'.tr(),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  '),
                    Expanded(child: _body(line)),
                  ],
                ),
              ),
          ]),
          const SizedBox(height: 14),
          if (!flex.optedIn) ...[
            _card([
              CheckboxListTile(
                key: const ValueKey('flex-rules-read'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _rulesRead,
                onChanged: (v) => setState(() => _rulesRead = v ?? false),
                title: _body(
                  'I accept the Flex 15 partner rules'
                  '${flex.rulesVersion.isEmpty ? '' : ' (v${flex.rulesVersion})'}',
                ),
              ),
              CheckboxListTile(
                key: const ValueKey('flex-bag-confirmed'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _bagConfirmed,
                onChanged: (v) => setState(() => _bagConfirmed = v ?? false),
                title: _body('My delivery bag can carry two parcels'),
              ),
            ]),
            const SizedBox(height: 14),
            TripPrimaryButton(
              label: 'Accept & Opt in',
              loading: flex.loading,
              onPressed: flex.rulesAvailable && _rulesRead && _bagConfirmed
                  ? _optIn
                  : null,
            ),
            if (!flex.loading && !flex.rulesAvailable && flex.error == null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: _body('Flex 15 is not available for you right now.'),
              ),
          ] else ...[
            _card([
              Row(
                children: [
                  Icon(Icons.check_circle, color: colorStatusGreen),
                  const SizedBox(width: 8),
                  Expanded(child: _title('You are opted in')),
                ],
              ),
              const SizedBox(height: 4),
              _body('You will receive Flex 15 job offers.'),
            ]),
            const SizedBox(height: 14),
            OutlinedButton(
              key: const ValueKey('flex-opt-out'),
              onPressed: flex.loading ? null : _optOut,
              child: const AppLocalizedText('Opt out of Flex 15'),
            ),
          ],
          if (flex.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: AppLocalizedText(
                flex.error!,
                translate: false,
                style: TextStyle(color: error, fontSize: Fonts.sizeRegular),
              ),
            ),
          const SizedBox(height: 22),
          _title('Reports & disputes'),
          const SizedBox(height: 8),
          if (flex.strikes.isEmpty)
            _card([_body('No reports.')])
          else
            for (final strike in flex.strikes)
              _StrikeTile(strike: strike, flex: flex),
        ],
      ),
    );
  }

  Widget _card(List<Widget> children) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: colorSurface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );

  Widget _title(String text) => AppLocalizedText(
    text,
    style: TextStyle(
      fontSize: Fonts.sizeBold,
      fontWeight: FontWeight.w700,
      color: colorregulartext,
    ),
  );

  Widget _body(String text) => AppLocalizedText(
    text,
    style: TextStyle(fontSize: Fonts.sizeRegular, color: colorRegularSubText),
  );
}

class _StrikeTile extends StatelessWidget {
  const _StrikeTile({required this.strike, required this.flex});
  final Map<String, dynamic> strike;
  final Flex15Provider flex;

  @override
  Widget build(BuildContext context) {
    final status = '${strike['status'] ?? ''}';
    final reason = '${strike['reason'] ?? ''}'.replaceAll('_', ' ');
    final canAppeal = status == 'applied' || status == 'upheld';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppLocalizedText(
                  'Order ${strike['orderId'] ?? strike['loadId'] ?? ''}',
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeBold,
                    fontWeight: FontWeight.w700,
                    color: colorregulartext,
                  ),
                ),
                AppLocalizedText(
                  '$reason · $status',
                  translate: false,
                  style: TextStyle(
                    fontSize: Fonts.sizeRegular,
                    color: colorRegularSubText,
                  ),
                ),
              ],
            ),
          ),
          if (canAppeal && strike['id'] != null)
            TextButton(
              onPressed: () => showFlexAppealSheet(
                context,
                flex: flex,
                strikeId: '${strike['id']}',
              ),
              child: const AppLocalizedText('Dispute'),
            ),
        ],
      ),
    );
  }
}

Future<List<String>> _pickEvidence() async {
  final images = await ImagePicker().pickMultiImage(limit: 5);
  return [for (final i in images) i.path];
}

/// Report an incident (e.g. a breakdown) on a held order.
Future<void> showFlexReportSheet(
  BuildContext context, {
  required Flex15Provider flex,
  required String loadId,
}) => _formSheet(
  context,
  title: 'Report an issue',
  hint: 'What happened?',
  reasons: const [
    'vehicle_breakdown',
    'accident',
    'medical_emergency',
    'other',
  ],
  submit: (reason, text, paths) =>
      flex.reportIncident(loadId: loadId, reason: reason, evidencePaths: paths),
  flex: flex,
);

Future<void> showFlexAppealSheet(
  BuildContext context, {
  required Flex15Provider flex,
  required String strikeId,
}) => _formSheet(
  context,
  title: 'Dispute a charge',
  hint: 'Explain why this should be reviewed',
  reasons: null,
  submit: (_, text, paths) =>
      flex.appeal(strikeId: strikeId, text: text, evidencePaths: paths),
  flex: flex,
);

Future<void> _formSheet(
  BuildContext context, {
  required String title,
  required String hint,
  required List<String>? reasons,
  required Future<bool> Function(String reason, String text, List<String> paths)
  submit,
  required Flex15Provider flex,
}) async {
  final text = TextEditingController();
  var reason = reasons?.first ?? '';
  var paths = <String>[];
  var sending = false;
  final done = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: colorSurface,
    builder: (sheetContext) => StatefulBuilder(
      builder: (sheetContext, setState) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.of(sheetContext).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppLocalizedText(
              title,
              style: TextStyle(
                fontSize: Fonts.sizeBold,
                fontWeight: FontWeight.w700,
                color: colorregulartext,
              ),
            ),
            if (reasons != null) ...[
              const SizedBox(height: 10),
              DropdownButton<String>(
                isExpanded: true,
                value: reason,
                items: [
                  for (final r in reasons)
                    DropdownMenuItem(
                      value: r,
                      child: AppLocalizedText(
                        r.replaceAll('_', ' '),
                        translate: false,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => reason = v ?? reason),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              controller: text,
              maxLines: 3,
              decoration: InputDecoration(hintText: hint),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: sending
                  ? null
                  : () async {
                      final picked = await _pickEvidence();
                      setState(() => paths = picked);
                    },
              icon: const Icon(Icons.attach_file),
              label: AppLocalizedText(
                paths.isEmpty
                    ? 'Add photos (optional)'
                    : '${paths.length} photo(s)',
                translate: paths.isEmpty,
              ),
            ),
            const SizedBox(height: 12),
            TripPrimaryButton(
              label: 'Submit',
              loading: sending,
              onPressed: () async {
                setState(() => sending = true);
                final ok = await submit(reason, text.text.trim(), paths);
                if (sheetContext.mounted) {
                  if (ok) {
                    Navigator.pop(sheetContext, true);
                  } else {
                    setState(() => sending = false);
                  }
                }
              },
            ),
          ],
        ),
      ),
    ),
  );
  text.dispose();
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: AppLocalizedText(
          done == true ? 'Submitted' : flex.error ?? 'Not submitted',
          translate: done == true,
        ),
      ),
    );
  }
}
