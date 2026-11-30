import 'shared_preferences.dart';

/// The driver's app settings (Settings screen), kept on the phone.
///
/// Notification switches are applied to the alerts the app shows itself.
/// Job alerts and the location choice are saved for the server to use once
/// it accepts them; it decides which jobs are offered today.
class DriverSettings {
  const DriverSettings({
    this.newRequestSound = true,
    this.newRequestVibration = true,
    this.jobUpdates = true,
    this.payouts = true,
    this.promotions = false,
    this.alertRadiusKm = 10,
    this.alertVehicleTypes = const [],
    this.scheduledJobs = true,
    this.shareLocationOnlyOnJobs = true,
  });

  /// New-request alerts: sound and vibration.
  final bool newRequestSound;
  final bool newRequestVibration;

  /// Notification categories.
  final bool jobUpdates;
  final bool payouts;
  final bool promotions;

  /// Job alerts: how far away, which vehicle types (empty = all) and
  /// whether to include scheduled (later-date) jobs.
  final int alertRadiusKm;
  final List<String> alertVehicleTypes;
  final bool scheduledJobs;

  /// Privacy: location is shared only while on a job.
  final bool shareLocationOnlyOnJobs;

  static const radiusOptions = [5, 10, 25, 50];

  /// Whether a notification of [category] (from
  /// PushNotificationPayload.category) should be shown.
  bool allows(String category) => switch (category) {
    'payout' => payouts,
    'promotion' => promotions,
    'job_update' => jobUpdates,
    _ => true,
  };

  DriverSettings copyWith({
    bool? newRequestSound,
    bool? newRequestVibration,
    bool? jobUpdates,
    bool? payouts,
    bool? promotions,
    int? alertRadiusKm,
    List<String>? alertVehicleTypes,
    bool? scheduledJobs,
    bool? shareLocationOnlyOnJobs,
  }) => DriverSettings(
    newRequestSound: newRequestSound ?? this.newRequestSound,
    newRequestVibration: newRequestVibration ?? this.newRequestVibration,
    jobUpdates: jobUpdates ?? this.jobUpdates,
    payouts: payouts ?? this.payouts,
    promotions: promotions ?? this.promotions,
    alertRadiusKm: alertRadiusKm ?? this.alertRadiusKm,
    alertVehicleTypes: alertVehicleTypes ?? this.alertVehicleTypes,
    scheduledJobs: scheduledJobs ?? this.scheduledJobs,
    shareLocationOnlyOnJobs:
        shareLocationOnlyOnJobs ?? this.shareLocationOnlyOnJobs,
  );

  Map<String, dynamic> toJson() => {
    'newRequestSound': newRequestSound,
    'newRequestVibration': newRequestVibration,
    'jobUpdates': jobUpdates,
    'payouts': payouts,
    'promotions': promotions,
    'alertRadiusKm': alertRadiusKm,
    'alertVehicleTypes': alertVehicleTypes,
    'scheduledJobs': scheduledJobs,
    'shareLocationOnlyOnJobs': shareLocationOnlyOnJobs,
  };

  factory DriverSettings.fromJson(Map<String, dynamic> json) {
    bool flag(String key, bool fallback) =>
        json[key] is bool ? json[key] as bool : fallback;
    const defaults = DriverSettings();
    final radius = json['alertRadiusKm'];
    final types = json['alertVehicleTypes'];
    return DriverSettings(
      newRequestSound: flag('newRequestSound', defaults.newRequestSound),
      newRequestVibration: flag(
        'newRequestVibration',
        defaults.newRequestVibration,
      ),
      jobUpdates: flag('jobUpdates', defaults.jobUpdates),
      payouts: flag('payouts', defaults.payouts),
      promotions: flag('promotions', defaults.promotions),
      alertRadiusKm: radius is num && radiusOptions.contains(radius.round())
          ? radius.round()
          : defaults.alertRadiusKm,
      alertVehicleTypes: types is List
          ? types.map((type) => type.toString()).toList()
          : defaults.alertVehicleTypes,
      scheduledJobs: flag('scheduledJobs', defaults.scheduledJobs),
      shareLocationOnlyOnJobs: flag(
        'shareLocationOnlyOnJobs',
        defaults.shareLocationOnlyOnJobs,
      ),
    );
  }

  static Future<DriverSettings> load() async {
    final saved = await AppPreferences.getDriverSettings();
    return saved == null
        ? const DriverSettings()
        : DriverSettings.fromJson(saved);
  }

  Future<void> save() => AppPreferences.setDriverSettings(toJson());
}
