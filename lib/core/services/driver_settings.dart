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
    this.offerAlerts = true,
    this.alertRadiusKm = 10,
    this.alertVehicleTypes = const [],
    this.scheduledJobs = true,
    this.shareLocationOnlyOnJobs = true,
  });

  /// New-request alerts: sound and vibration.
  final bool newRequestSound;
  final bool newRequestVibration;

  /// Notification categories.
  /// Job alerts: always on while the driver is online (see [enforced]).
  final bool jobUpdates;
  final bool payouts;

  /// Offer alerts (discounts, incentives).
  final bool offerAlerts;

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
    'promotion' => offerAlerts,
    'job_update' => jobUpdates,
    _ => true,
  };

  DriverSettings copyWith({
    bool? newRequestSound,
    bool? newRequestVibration,
    bool? jobUpdates,
    bool? payouts,
    bool? offerAlerts,
    int? alertRadiusKm,
    List<String>? alertVehicleTypes,
    bool? scheduledJobs,
    bool? shareLocationOnlyOnJobs,
  }) => DriverSettings(
    newRequestSound: newRequestSound ?? this.newRequestSound,
    newRequestVibration: newRequestVibration ?? this.newRequestVibration,
    jobUpdates: jobUpdates ?? this.jobUpdates,
    payouts: payouts ?? this.payouts,
    offerAlerts: offerAlerts ?? this.offerAlerts,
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
    'offerAlerts': offerAlerts,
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
      // Older builds saved this as 'promotions'.
      offerAlerts: flag(
        'offerAlerts',
        flag('promotions', defaults.offerAlerts),
      ),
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

  /// While the driver is online, Job Alerts and Offer Alerts cannot be off.
  /// The saved choice is kept and applies again once they go offline.
  DriverSettings enforced({required bool online}) =>
      online ? copyWith(jobUpdates: true, offerAlerts: true) : this;

  /// The saved settings with the online restriction applied, so every
  /// reader (alerts, push) sees the same rules as the Settings screen.
  static Future<DriverSettings> load() async {
    final saved = await AppPreferences.getDriverSettings();
    final settings = saved == null
        ? const DriverSettings()
        : DriverSettings.fromJson(saved);
    return settings.enforced(
      online: await AppPreferences.getDriverOnline() ?? false,
    );
  }

  /// The saved settings as the driver set them, without the online rule.
  static Future<DriverSettings> loadSaved() async {
    final saved = await AppPreferences.getDriverSettings();
    return saved == null
        ? const DriverSettings()
        : DriverSettings.fromJson(saved);
  }

  Future<void> save() => AppPreferences.setDriverSettings(toJson());
}
