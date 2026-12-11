import '../../profile/provider/profile_provider.dart';
import '../../../core/utils/aadhaar_details.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'dart:convert';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import '../../../core/constants/app_text_styles.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/constants/design_metrics.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/surepass_kyc_service.dart';
import '../../../core/widgets/movezo_primary_button.dart';
import '../screens/digilocker_sdk_screen.dart';
import 'package:movezodriver/core/constants/common_font.dart';
import '../../../core/widgets/movezo_dialog.dart';

class SurepassKycPanel extends StatefulWidget {
  const SurepassKycPanel({
    super.key,
    this.service,
    required this.savedKyc,
    this.disabled = false,
    this.onVerifiedChanged,
    this.onStatusChanged,
    this.startRequest = 0,
    this.showLicenceCheck = true,
    this.onContinue,
  });
  final SurepassKycService? service;
  final bool savedKyc;
  final bool disabled;

  /// Each change opens DigiLocker, unless Aadhaar is already verified.
  final int startRequest;

  /// The licence check needs a saved manual KYC, so the DigiLocker-only flow
  /// hides it.
  final bool showLicenceCheck;

  /// Called whenever the DigiLocker Aadhaar status is (re)loaded.
  final ValueChanged<bool>? onVerifiedChanged;

  /// Called with each KYC status read. Besides Aadhaar it reports the
  /// separate PAN and licence checks (panVerified, drivingLicenceVerified).
  final ValueChanged<Map<String, dynamic>>? onStatusChanged;

  /// When set, finishing DigiLocker continues the flow: it runs right after a
  /// session comes back verified, and the main button becomes "Continue"
  /// for an already verified driver.
  final VoidCallback? onContinue;
  @override
  State<SurepassKycPanel> createState() => _SurepassKycPanelState();
}

class _SurepassKycPanelState extends State<SurepassKycPanel> {
  late final _service = widget.service ?? SurepassKycService();
  bool _busy = false;
  String? _error;
  Map<String, dynamic> _status = {};
  Map<String, dynamic> _licence = {};
  Timer? _poll;
  int _polls = 0;
  bool _profileUpdated = false;

  /// The backend allows a status read at most every 10 seconds while
  /// Aadhaar is pending; stop after about two minutes.
  static const pollInterval = Duration(seconds: 10);
  static const maxPolls = 12;

  @override
  void initState() {
    super.initState();
    // Show the latest status as soon as the tab opens; errors stay silent
    // here because the driver has not asked for anything yet.
    _service.status().then((status) {
      if (!mounted) return;
      _apply(status);
      _pollWhilePending();
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  /// Re-reads the status while a session is pending (webhooks can lag).
  void _pollWhilePending() {
    _poll?.cancel();
    _polls = 0;
    if (_currentState != 'pending') return;
    _poll = Timer.periodic(pollInterval, (timer) async {
      if (!mounted || _busy || ++_polls > maxPolls) {
        if (!mounted || _polls > maxPolls) timer.cancel();
        return;
      }
      try {
        await _refresh();
      } catch (_) {
        // A failed poll is retried on the next tick.
      }
      if (!mounted || _currentState != 'pending') {
        timer.cancel();
        if (mounted && _currentState == 'verified') {
          widget.onContinue?.call();
        }
      }
    });
  }

  @override
  void didUpdateWidget(SurepassKycPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.startRequest != oldWidget.startRequest) {
      // Navigation and setState must not run during this build.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startIfNeeded();
      });
    }
  }

  String _stateLabel(dynamic value) => switch (value?.toString()) {
    'pending' => 'surepass_pending'.tr(),
    'verified' => 'surepass_verified'.tr(),
    'failed' => 'surepass_failed'.tr(),
    'expired' => 'surepass_expired'.tr(),
    'aadhaar_missing' => 'surepass_aadhaar_missing'.tr(),
    null || '' => 'surepass_status_not_started'.tr(),
    _ => value.toString(),
  };

  /// Latest DigiLocker state: verified wins over any older session. Aadhaar
  /// is compulsory: a completed session that didn't share Aadhaar (the
  /// driver unticked it in DigiLocker) is 'aadhaar_missing', not verified.
  String? get _currentState {
    final sessions = _status['sessions'] ?? _status['recentSessions'];
    final states = <String>[
      if (_status['providerStatus'] != null)
        _status['providerStatus'].toString(),
      if (_status['status'] != null) _status['status'].toString(),
      if (sessions is List)
        for (final session in sessions.whereType<Map>())
          if (session['status'] != null) session['status'].toString(),
    ];
    final aadhaar = _status['aadhaarVerified'];
    if (aadhaar == true) return 'verified';
    if (states.contains('verified')) {
      // Servers without the flag: the session result is all there is.
      return aadhaar == false ? 'aadhaar_missing' : 'verified';
    }
    return states.isEmpty ? null : states.first;
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy || widget.disabled) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await operation();
    } on ApiException catch (e) {
      // Server messages (e.g. backend Surepass configuration errors) are not
      // translation keys; show localized copy instead of the raw text.
      final key = e.message.trExists()
          ? e.message
          : e.statusCode >= 500
          ? 'surepass_unavailable'
          : 'surepass_response_error';
      if (mounted) setState(() => _error = key);
    } catch (_) {
      if (mounted) setState(() => _error = 'surepass_response_error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh() async {
    final status = await _service.status();
    if (mounted) _apply(status);
  }

  void _apply(Map<String, dynamic> status) {
    setState(() => _status = status);
    widget.onVerifiedChanged?.call(_currentState == 'verified');
    widget.onStatusChanged?.call(status);
    if (_currentState == 'verified') unawaited(_updateProfile());
    // Approved: the profile and onboarding state are read again.
    final profile = context.read<ProfileProvider?>();
    if (status['kycStatus'] == 'approved' &&
        profile != null &&
        !profile.isKycVerified) {
      unawaited(profile.load());
    }
  }

  /// Copies the verified Aadhaar details to the driver's profile.
  Future<void> _updateProfile() async {
    final profile = context.read<ProfileProvider?>();
    if (profile == null || _profileUpdated) return;
    _profileUpdated = true;
    try {
      await profile.updateFromAadhaar(
        AadhaarDetails.fromXml(await _service.downloadAadhaar()),
      );
    } catch (_) {
      // No document yet: tried again the next time the status is read.
      _profileUpdated = false;
    }
  }

  Future<void> _start() => _run(_launch);

  /// Re-reads the server status first so a verified driver is not sent
  /// through DigiLocker (and charged) again.
  Future<void> _startIfNeeded() => _run(() async {
    await _refresh();
    if (!mounted || _currentState == 'verified') return;
    await _launch();
  });

  Future<void> _launch() async {
    final session = await _service.initiate();
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => DigilockerSdkScreen(session: session)),
    );
    // Refresh on every return, including back, failure and expiry. Webhooks can be delayed.
    if (mounted) await _refresh();
    if (mounted && _currentState == 'verified') widget.onContinue?.call();
    if (mounted) _pollWhilePending();
  }

  Future<void> _document() => _run(() async {
    final bytes = await _service.downloadAadhaar();
    final xml = utf8.decode(bytes);
    if (!xml.trimLeft().startsWith('<')) {
      throw const FormatException('Invalid XML');
    }
    if (!mounted) return;
    await showMovezoDialog<void>(
      context,
      title: 'surepass_document'.tr(),
      content: SingleChildScrollView(child: SelectableText(xml)),
      actions: [
        MovezoDialogAction(
          label: 'surepass_close'.tr(),
          value: null,
          primary: true,
        ),
      ],
    );
  });

  @override
  Widget build(BuildContext context) {
    final disabled = _busy || widget.disabled;
    final state = _currentState;
    final verified = state == 'verified';
    final canContinue = verified && widget.onContinue != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: verified ? themed(0xFFF1FBF1) : vehicleSelectedCardColor,
            borderRadius: BorderRadius.circular(DesignMetrics.cardRadius),
            border: Border.all(
              color: verified
                  ? colorGreen.withValues(alpha: 0.4)
                  : colorsecondary.withValues(alpha: 0.18),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colorSurface,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      verified ? Icons.verified_rounded : Icons.shield_outlined,
                      color: verified ? colorGreen : colorsecondary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'surepass_title'.tr(),
                      style: AppTextStyles.bold,
                    ),
                  ),
                  _StatusChip(label: _stateLabel(state), state: state),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'kyc_digilocker_desc'.tr(),
                style: AppTextStyles.regular.copyWith(height: 1.4),
              ),
              const SizedBox(height: 14),
              MovezoPrimaryButton(
                label: canContinue
                    ? 'continue'.tr()
                    : verified
                    ? 'surepass_refresh'.tr()
                    : 'surepass_start'.tr(),
                icon: verified && !canContinue
                    ? Icons.refresh_rounded
                    : Icons.arrow_forward_rounded,
                // The parent is busy submitting after Continue.
                loading: _busy || (canContinue && widget.disabled),
                onPressed: disabled
                    ? null
                    : canContinue
                    ? widget.onContinue
                    : verified
                    ? () => _run(_refresh)
                    : _start,
              ),
              if (_busy)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: LinearProgressIndicator(minHeight: 2),
                ),
              if (state == 'aadhaar_missing') ...[
                const SizedBox(height: 10),
                Text(
                  'surepass_aadhaar_required'.tr(),
                  style: AppTextStyles.regular.copyWith(color: error),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!.tr(),
                  style: AppTextStyles.regular.copyWith(color: error),
                ),
              ],
              const SizedBox(height: 6),
              Wrap(
                spacing: 4,
                children: [
                  if (!verified || canContinue)
                    _LinkButton(
                      label: 'surepass_refresh'.tr(),
                      icon: Icons.refresh_rounded,
                      onPressed: disabled ? null : () => _run(_refresh),
                    ),
                  _LinkButton(
                    label: 'surepass_document'.tr(),
                    icon: Icons.description_outlined,
                    onPressed: disabled || !verified ? null : _document,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'surepass_boundary'.tr(),
          style: AppTextStyles.regular.copyWith(
            fontSize: Fonts.sizeRegular - 1,
            height: 1.4,
          ),
        ),
        if (widget.showLicenceCheck) ..._licenceCheck(disabled),
      ],
    );
  }

  List<Widget> _licenceCheck(bool disabled) {
    return [
      const SizedBox(height: 12),
      // Driving-licence check runs against the saved KYC on the server.
      OutlinedButton.icon(
        onPressed: disabled || !widget.savedKyc
            ? null
            : () => _run(() async {
                final result = await _service.verifyDrivingLicense();
                if (mounted) setState(() => _licence = result);
              }),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(DesignMetrics.controlHeight),
          foregroundColor: colorsecondary,
          side: BorderSide(color: colorsecondary.withValues(alpha: 0.4)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignMetrics.buttonRadius),
          ),
        ),
        icon: const Icon(Icons.badge_outlined, size: 18),
        label: Text(
          'surepass_verify_license'.tr(),
          style: AppTextStyles.bold.copyWith(
            fontSize: Fonts.sizeRegular + 1,
            color: widget.savedKyc ? colorsecondary : colorRegularSubText,
          ),
        ),
      ),
      if (_licence.isNotEmpty) ...[
        const SizedBox(height: 8),
        Text(
          'surepass_license_result'.tr(
            args: [
              _stateLabel(
                _licence['status'] ??
                    (_licence['verified'] == true
                        ? 'verified'
                        : 'surepass_check_status'.tr()),
              ),
            ],
          ),
          style: AppTextStyles.regular.copyWith(color: colorregulartext),
        ),
      ],
      if (!widget.savedKyc) ...[
        const SizedBox(height: 8),
        Text(
          'surepass_save_first'.tr(),
          style: AppTextStyles.regular.copyWith(
            fontSize: Fonts.sizeRegular - 1,
            height: 1.4,
          ),
        ),
      ],
    ];
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.label, required this.state});

  final String label;
  final String? state;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      'verified' => colorGreen,
      'failed' || 'expired' || 'aadhaar_missing' => error,
      'pending' => themed(0xFFE59500),
      _ => colorRegularSubText,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: AppTextStyles.bold.copyWith(
          fontSize: Fonts.sizeRegular - 2,
          color: color,
        ),
      ),
    );
  }
}

class _LinkButton extends StatelessWidget {
  const _LinkButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: colorsecondary,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        visualDensity: VisualDensity.compact,
      ),
      icon: Icon(icon, size: 16),
      label: Text(
        label,
        style: AppTextStyles.regular.copyWith(
          color: onPressed == null ? colorDarkGrey : colorsecondary,
        ),
      ),
    );
  }
}
