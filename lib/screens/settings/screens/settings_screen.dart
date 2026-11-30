import 'package:flutter_svg/flutter_svg.dart';
import 'package:movezodriver/core/constants/launch_scope.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/services/driver_settings.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../../profile/widgets/profile_components.dart';
import '../../vehicle/provider/vehicle_provider.dart';
import '../../flex15/flex15_provider.dart';
import '../data/settings_api.dart';
import '../../driver/job_lock.dart';
import '../../flex15/flex15_screen.dart';
import 'delete_account_screen.dart';
import 'legal_document_screen.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

/// "1.0.0 (12)" from the installed app.
Future<String> appVersionLabel() async {
  final info = await PackageInfo.fromPlatform();
  return info.buildNumber.isEmpty
      ? info.version
      : '${info.version} (${info.buildNumber})';
}

/// Settings: notifications, job alerts, privacy, legal, app version and
/// delete account. Choices are saved on the phone as they change.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.api});
  final SettingsApi? api;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final SettingsApi _api = widget.api ?? SettingsApi();
  DriverSettings _settings = const DriverSettings();
  String _version = '';

  @override
  void initState() {
    super.initState();
    DriverSettings.load().then((value) {
      if (mounted) setState(() => _settings = value);
    });
    appVersionLabel()
        .then((value) {
          if (mounted) setState(() => _version = value);
        })
        .catchError((_) {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final vehicles = context.read<VehicleProvider?>();
      if (vehicles != null && vehicles.vehicleClasses.isEmpty) {
        vehicles.loadVehicleClasses();
      }
    });
  }

  void _update(DriverSettings value) {
    setState(() => _settings = value);
    value.save();
  }

  void _open(Widget screen) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

  Future<void> _pickRadius() async {
    final picked = await _optionsSheet<int>(
      title: 'settings_alert_radius',
      options: [
        for (final km in DriverSettings.radiusOptions)
          (km, 'settings_radius_km'.tr(args: ['$km'])),
      ],
      selected: {_settings.alertRadiusKm},
    );
    if (picked != null && picked.isNotEmpty) {
      _update(_settings.copyWith(alertRadiusKm: picked.first));
    }
  }

  Future<void> _pickVehicleTypes() async {
    final vehicles = context.read<VehicleProvider?>();
    final codes = vehicles?.vehicleClasses ?? const <String>[];
    if (codes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: AppLocalizedText('settings_vehicle_types_unavailable'.tr()),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final picked = await _optionsSheet<String>(
      title: 'settings_vehicle_types',
      options: [
        for (final code in codes) (code, vehicles!.vehicleClassName(code)),
      ],
      selected: _settings.alertVehicleTypes.toSet(),
      multiple: true,
    );
    if (picked != null) {
      // None ticked means all types.
      _update(_settings.copyWith(alertVehicleTypes: picked.toList()));
    }
  }

  /// A bottom sheet of [options]; [multiple] allows ticking several, with
  /// Done. Returns the choice, or null when dismissed.
  Future<Set<T>?> _optionsSheet<T>({
    required String title,
    required List<(T, String)> options,
    required Set<T> selected,
    bool multiple = false,
  }) => showModalBottomSheet<Set<T>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: colorSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) {
      final chosen = {...selected};
      return StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * 0.7,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                  child: AppLocalizedText(
                    title.tr(),
                    style: TextStyle(
                      fontSize: Fonts.sizeBold + 2,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                ),
                Divider(height: 1, color: colorborder.withValues(alpha: 0.5)),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final (value, label) in options)
                        ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                          ),
                          title: AppLocalizedText(
                            label,
                            translate: false,
                            style: TextStyle(
                              fontSize: Fonts.sizeBold,
                              fontWeight: chosen.contains(value)
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: chosen.contains(value)
                                  ? colorsecondary
                                  : colorregulartext,
                            ),
                          ),
                          trailing: chosen.contains(value)
                              ? Icon(
                                  multiple
                                      ? Icons.check_box_rounded
                                      : Icons.check_circle_rounded,
                                  color: colorsecondary,
                                )
                              : multiple
                              ? Icon(
                                  Icons.check_box_outline_blank_rounded,
                                  color: colorDarkGrey,
                                )
                              : null,
                          onTap: () {
                            if (!multiple) {
                              Navigator.pop(sheetContext, {value});
                              return;
                            }
                            setSheetState(
                              () => chosen.contains(value)
                                  ? chosen.remove(value)
                                  : chosen.add(value),
                            );
                          },
                        ),
                    ],
                  ),
                ),
                if (multiple)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                    child: FilledButton(
                      onPressed: () => Navigator.pop(sheetContext, chosen),
                      style: FilledButton.styleFrom(
                        backgroundColor: colorsecondary,
                        minimumSize: const Size.fromHeight(44),
                      ),
                      child: AppLocalizedText('settings_done'.tr()),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final s = _settings;
    final vehicleCount = s.alertVehicleTypes.length;
    return Scaffold(
      backgroundColor: colorbackground,
      appBar: const CommonAppBar(
        title: 'settings',
        subtitle: 'settings_subtitle',
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(25, 8, 25, 32),
        children: [
          ProfileSectionTitle('settings_notifications'.tr()),
          ProfileMenuCard(
            children: [
              _SwitchRow(
                keyName: 'request-sound',
                title: 'settings_request_sound',
                subtitle: 'settings_request_sound_sub',
                value: s.newRequestSound,
                onChanged: (v) => _update(s.copyWith(newRequestSound: v)),
              ),
              _SwitchRow(
                keyName: 'request-vibration',
                title: 'settings_request_vibration',
                value: s.newRequestVibration,
                onChanged: (v) => _update(s.copyWith(newRequestVibration: v)),
              ),
              _SwitchRow(
                keyName: 'job-updates',
                title: 'settings_job_updates',
                subtitle: 'settings_job_updates_sub',
                value: s.jobUpdates,
                onChanged: (v) => _update(s.copyWith(jobUpdates: v)),
              ),
              // No withdrawals in Phase 1 (LaunchScope).
              if (LaunchScope.withdrawals)
                _SwitchRow(
                  keyName: 'payouts',
                  title: 'settings_payouts',
                  subtitle: 'settings_payouts_sub',
                  value: s.payouts,
                  onChanged: (v) => _update(s.copyWith(payouts: v)),
                ),
              _SwitchRow(
                keyName: 'promotions',
                title: 'settings_promotions',
                subtitle: 'settings_promotions_sub',
                value: s.promotions,
                onChanged: (v) => _update(s.copyWith(promotions: v)),
                showDivider: false,
              ),
            ],
          ),
          ProfileSectionTitle('settings_job_alerts'.tr()),
          ProfileMenuCard(
            children: [
              _NavRow(
                keyName: 'alert-radius',
                title: 'settings_alert_radius',
                value: 'settings_radius_km'.tr(args: ['${s.alertRadiusKm}']),
                onTap: _pickRadius,
              ),
              _NavRow(
                keyName: 'vehicle-types',
                title: 'settings_vehicle_types',
                value: vehicleCount == 0
                    ? 'settings_all_types'.tr()
                    : 'settings_types_selected'.tr(args: ['$vehicleCount']),
                onTap: _pickVehicleTypes,
              ),
              _SwitchRow(
                keyName: 'scheduled-jobs',
                title: 'settings_scheduled_jobs',
                subtitle: 'settings_scheduled_jobs_sub',
                value: s.scheduledJobs,
                onChanged: (v) => _update(s.copyWith(scheduledJobs: v)),
                showDivider: false,
              ),
            ],
          ),
          ProfileSectionTitle('settings_privacy'.tr()),
          ProfileMenuCard(
            children: [
              _SwitchRow(
                keyName: 'location-on-jobs',
                title: 'settings_location_on_jobs',
                subtitle: 'settings_location_on_jobs_sub',
                value: s.shareLocationOnlyOnJobs,
                onChanged: (v) =>
                    _update(s.copyWith(shareLocationOnlyOnJobs: v)),
                showDivider: false,
              ),
            ],
          ),
          ProfileMenuCard(
            children: [
              _NavRow(
                keyName: 'flex15',
                title: 'flex15_settings_title',
                // Movezo line-icon style in the Flex chip colours.
                leading: SvgPicture.asset(
                  'assets/icons_svg/flex15_badge.svg',
                  width: 32,
                  height: 32,
                ),
                chip: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFE7FF),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: AppLocalizedText(
                    context.watch<Flex15Provider>().optedIn
                        ? 'flex15_chip_on'.tr()
                        : 'flex15_chip_off'.tr(),
                    translate: false,
                    style: const TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF6D33E0),
                    ),
                  ),
                ),
                showDivider: false,
                onTap: () => _open(const Flex15Screen()),
              ),
            ],
          ),
          ProfileSectionTitle('settings_about'.tr()),
          ProfileMenuCard(
            children: [
              _NavRow(
                keyName: 'terms',
                title: 'settings_terms',
                onTap: () => _open(
                  LegalDocumentScreen(
                    title: 'settings_terms',
                    load: _api.termsAndConditions,
                  ),
                ),
              ),
              _NavRow(
                keyName: 'privacy-policy',
                title: 'settings_privacy_policy',
                onTap: () => _open(
                  LegalDocumentScreen(
                    title: 'settings_privacy_policy',
                    load: _api.privacyPolicy,
                  ),
                ),
              ),
              _NavRow(
                keyName: 'app-version',
                title: 'settings_app_version',
                value: _version.isEmpty ? '—' : _version,
                showDivider: false,
              ),
            ],
          ),
          const SizedBox(height: 18),
          ProfileMenuCard(
            children: [
              _NavRow(
                keyName: 'delete-account',
                title: 'delete_account',
                destructive: true,
                showDivider: false,
                onTap: () {
                  if (JobLock.blocks(context)) return;
                  _open(DeleteAccountScreen(api: _api));
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.keyName,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.showDivider = true,
  });
  final String keyName;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool showDivider;

  @override
  Widget build(BuildContext context) => _RowFrame(
    showDivider: showDivider,
    child: Row(
      children: [
        Expanded(
          child: _RowText(title: title, subtitle: subtitle),
        ),
        Switch(
          key: ValueKey('settings-$keyName'),
          value: value,
          onChanged: onChanged,
          activeThumbColor: Colors.white,
          activeTrackColor: colorsecondary,
        ),
      ],
    ),
  );
}

class _NavRow extends StatelessWidget {
  const _NavRow({
    required this.keyName,
    required this.title,
    this.value,
    this.onTap,
    this.destructive = false,
    this.showDivider = true,
    this.leading,
    this.chip,
  });
  final String keyName;
  final String title;

  /// Optional 32 px badge before the title (Flex 15).
  final Widget? leading;

  /// Optional small chip after the title, e.g. "FLEX 15".
  final Widget? chip;
  final String? value;
  final VoidCallback? onTap;
  final bool destructive;
  final bool showDivider;

  @override
  Widget build(BuildContext context) => InkWell(
    key: ValueKey('settings-$keyName'),
    onTap: onTap,
    child: _RowFrame(
      showDivider: showDivider,
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: _RowText(
              title: title,
              color: destructive ? Colors.red.shade700 : null,
            ),
          ),
          if (chip != null) ...[chip!, const SizedBox(width: 8)],
          if (value != null)
            AppLocalizedText(
              value!,
              translate: false,
              style: TextStyle(
                fontSize: Fonts.sizeRegular + 1,
                color: colorRegularSubText,
              ),
            ),
          if (onTap != null)
            AppIcon(
              CommonImages.Arrow_right,
              color: destructive ? Colors.red.shade700 : colorDarkGrey,
            ),
        ],
      ),
    ),
  );
}

class _RowFrame extends StatelessWidget {
  const _RowFrame({required this.child, required this.showDivider});
  final Widget child;
  final bool showDivider;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 52),
    padding: const EdgeInsets.symmetric(vertical: 6),
    decoration: BoxDecoration(
      border: showDivider
          ? Border(
              bottom: BorderSide(color: colorborder.withValues(alpha: 0.4)),
            )
          : null,
    ),
    child: child,
  );
}

class _RowText extends StatelessWidget {
  const _RowText({required this.title, this.subtitle, this.color});
  final String title;
  final String? subtitle;
  final Color? color;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppLocalizedText(
        title.tr(),
        style: TextStyle(
          fontSize: Fonts.sizeBold,
          fontWeight: FontWeight.w600,
          color: color ?? colorregulartext,
        ),
      ),
      if (subtitle != null) ...[
        const SizedBox(height: 2),
        AppLocalizedText(
          subtitle!.tr(),
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            height: 1.3,
            color: colorRegularSubText,
          ),
        ),
      ],
    ],
  );
}
