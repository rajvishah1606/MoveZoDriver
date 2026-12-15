import 'package:flutter/services.dart';
import 'package:android_intent_plus/android_intent.dart';
import 'package:android_intent_plus/flag.dart';
import '../utils/app_log.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, AppLifecycleState, Color, WidgetsBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'device_registration_service.dart';
import 'driver_settings.dart';
import 'notification_router.dart';
import 'push_notice.dart';
import 'push_notification_payload.dart';
import 'request_notification.dart';
import 'request_overlay.dart';
import 'scheduled_job_reminders.dart';
import 'shared_preferences.dart';

/// The phone's default ringtone, so a new request rings like a call.
const _ringtone = UriAndroidNotificationSound(
  'content://settings/system/ringtone',
);

/// One id for every new-request alert, so a newer request replaces the
/// ringing one and [PushNotificationService.stopRequestRing] can stop it.
const _requestNotificationId = 7001;

/// The banner's buttons on a new request, and the key they are passed on
/// under to the request popup.
const acceptRequestAction = 'accept_request';
const rejectRequestAction = 'reject_request';
const requestActionKey = 'requestAction';

/// Movezo blue, tinting the icon and buttons.
const _brandColor = Color(0xFF1648FF);

/// Android's FLAG_INSISTENT: the sound repeats until the alert is cancelled,
/// opened or dismissed.
const _flagInsistent = 4;

/// Stop ringing after this long even if nobody answers.
const _requestRingTimeoutMs = 60000;

// A channel's sound can't change once created, so the ringtone channels
// have new ids (the old 'movezo_trip_requests' one is no longer used).
const AndroidNotificationChannel _tripRequestChannel =
    AndroidNotificationChannel(
      'movezo_trip_requests_ring',
      'Trip requests',
      description: 'New Movezo delivery requests',
      importance: Importance.max,
      playSound: true,
      sound: _ringtone,
      audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
      enableVibration: true,
    );

/// New-request channels for each sound/vibration setting: on Android 8+
/// these are fixed per channel, so the app picks one.
const _quietRequestChannels = [
  AndroidNotificationChannel(
    'movezo_trip_requests_vibrate',
    'Trip requests (vibrate only)',
    description: 'New Movezo delivery requests without sound',
    importance: Importance.max,
    playSound: false,
    enableVibration: true,
  ),
  AndroidNotificationChannel(
    'movezo_trip_requests_ring_only',
    'Trip requests (sound only)',
    description: 'New Movezo delivery requests without vibration',
    importance: Importance.max,
    playSound: true,
    sound: _ringtone,
    audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
    enableVibration: false,
  ),
  AndroidNotificationChannel(
    'movezo_trip_requests_silent',
    'Trip requests (silent)',
    description: 'New Movezo delivery requests without sound or vibration',
    importance: Importance.high,
    playSound: false,
    enableVibration: false,
  ),
];

/// New requests while the app is open, where the popup is the alert: the
/// same sounds, but default importance, so no banner drops over the popup.
/// In the order of (sound and vibration), vibrate only, sound only, silent.
const _openRequestChannels = [
  AndroidNotificationChannel(
    'movezo_trip_requests_open_ring',
    'Trip requests while using the app',
    description: 'Rings for a request shown in the app',
    importance: Importance.defaultImportance,
    playSound: true,
    sound: _ringtone,
    audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
    enableVibration: true,
  ),
  AndroidNotificationChannel(
    'movezo_trip_requests_open_vibrate',
    'Trip requests while using the app (vibrate only)',
    description: 'Vibrates for a request shown in the app',
    importance: Importance.defaultImportance,
    playSound: false,
    enableVibration: true,
  ),
  AndroidNotificationChannel(
    'movezo_trip_requests_open_ring_only',
    'Trip requests while using the app (sound only)',
    description: 'Rings for a request shown in the app, without vibration',
    importance: Importance.defaultImportance,
    playSound: true,
    sound: _ringtone,
    audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
    enableVibration: false,
  ),
  AndroidNotificationChannel(
    'movezo_trip_requests_open_silent',
    'Trip requests while using the app (silent)',
    description: 'A request shown in the app, without sound or vibration',
    importance: Importance.low,
    playSound: false,
    enableVibration: false,
  ),
];

/// Job updates, payouts and promotions.
const _updatesChannel = AndroidNotificationChannel(
  'movezo_updates',
  'Job updates',
  description: 'Job, payout and offer updates from Movezo',
  importance: Importance.high,
);

Future<void> _createChannels(FlutterLocalNotificationsPlugin plugin) async {
  final android = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  for (final channel in [
    _tripRequestChannel,
    ..._quietRequestChannels,
    ..._openRequestChannels,
    _updatesChannel,
  ]) {
    await android?.createNotificationChannel(channel);
  }
}

/// Whether the driver can see the app (true while it is starting, too).
bool _isAppOpen() => switch (WidgetsBinding.instance.lifecycleState) {
  null || AppLifecycleState.resumed || AppLifecycleState.inactive => true,
  _ => false,
};

/// How to show a notification of [category] under [settings], or null when
/// the driver turned that category off. A new request with [request] expands
/// to its details and counts down to its expiry. It drops down as a banner,
/// unless the app is open ([appOpen]) and showing the request's popup: then
/// it only rings.
@visibleForTesting
NotificationDetails? notificationDetailsFor(
  String category,
  DriverSettings settings, {
  RequestNotificationContent? request,
  DateTime? now,
  bool appOpen = false,
  // The request popup over other apps is up: it holds the buttons, but the
  // full-screen intent stays so a sleeping screen still wakes.
  bool overlayShown = false,
}) {
  final left = request?.remaining(now ?? DateTime.now());
  final counting = left != null && left > Duration.zero;
  if (!settings.allows(category)) return null;
  final AndroidNotificationChannel channel;
  if (category != 'new_request') {
    channel = _updatesChannel;
  } else {
    final index = switch ((
      settings.newRequestSound,
      settings.newRequestVibration,
    )) {
      (true, true) => 0,
      (false, true) => 1,
      (true, false) => 2,
      (false, false) => 3,
    };
    channel = appOpen
        ? _openRequestChannels[index]
        : [_tripRequestChannel, ..._quietRequestChannels][index];
  }
  final ringing = category == 'new_request' && channel.playSound;
  return NotificationDetails(
    android: AndroidNotificationDetails(
      channel.id,
      channel.name,
      channelDescription: channel.description,
      importance: channel.importance,
      // Before Android 8, the priority decides the banner.
      priority: appOpen ? Priority.defaultPriority : Priority.high,
      playSound: channel.playSound,
      sound: channel.sound,
      audioAttributesUsage: channel.audioAttributesUsage,
      enableVibration: channel.enableVibration,
      icon: 'ic_stat_movezo',
      color: _brandColor,
      // A new request with its details can be answered from the banner. Both
      // buttons open the app, which accepts or rejects as its popup does.
      actions: request == null || appOpen || overlayShown
          ? null
          : [
              AndroidNotificationAction(
                acceptRequestAction,
                request.isBid ? 'Send Bid' : 'Accept',
                showsUserInterface: true,
              ),
              const AndroidNotificationAction(
                rejectRequestAction,
                'Reject',
                showsUserInterface: true,
              ),
            ],
      // A new request opens the app's own request popup (over the lock
      // screen and other apps) instead of only a banner; with the phone in
      // use, Android shows the banner and its buttons as usual.
      fullScreenIntent: category == 'new_request' && !appOpen,
      // A new request keeps ringing until it is handled or times out.
      additionalFlags: ringing ? Int32List.fromList([_flagInsistent]) : null,
      // A new request stays up like a call, readable on the lock screen
      // without opening the app.
      category: category == 'new_request'
          ? AndroidNotificationCategory.call
          : null,
      visibility: category == 'new_request'
          ? NotificationVisibility.public
          : null,
      timeoutAfter: category != 'new_request'
          ? null
          : counting
          ? left.inMilliseconds
          : _requestRingTimeoutMs,
      styleInformation: request == null
          ? null
          : BigTextStyleInformation(
              request.details,
              contentTitle: request.title,
            ),
      when: counting ? request!.expiresAt!.millisecondsSinceEpoch : null,
      usesChronometer: counting,
      chronometerCountDown: counting,
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: !appOpen,
      presentBanner: !appOpen,
      presentList: !appOpen,
      presentBadge: true,
      presentSound: category != 'new_request' || settings.newRequestSound,
    ),
  );
}

int _notificationId(String category, RemoteMessage message) {
  if (category == 'new_request') return _requestNotificationId;
  final event = DriverEvent.of(message.data);
  if (event != null) return _eventNotificationId(event.key);
  return message.messageId?.hashCode ?? DateTime.now().millisecondsSinceEpoch;
}

/// One id per event, the same in every isolate, so the socket's banner and
/// the push's are one.
int _eventNotificationId(String key) =>
    key.codeUnits.fold(17, (hash, unit) => (hash * 31 + unit) & 0x3fffffff) +
    10000000;

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
  AppLog.push(
    'background message ${message.messageId}: data=${message.data} '
    'notification=${message.notification?.title}',
  );

  // Android/iOS display a notification payload themselves. For Android
  // data-only messages, create the visible notification in this isolate. A
  // new request always needs it: the system's own is plain text, without
  // buttons, so it is replaced.
  if (kIsWeb || !Platform.isAndroid) return;
  if (message.notification == null ||
      PushNotificationPayload.isNamedLoadOffer(message.data)) {
    await _showBackgroundDataNotification(message);
    return;
  }
  // The system shows this one: drop the banner the socket put up for the
  // same event, and keep the socket from adding one.
  final event = DriverEvent.of(message.data);
  if (event != null && !await AppPreferences.claimEventAlert(event.key)) {
    final plugin = await _backgroundPlugin();
    await plugin.cancel(id: _eventNotificationId(event.key));
  }
}

Future<FlutterLocalNotificationsPlugin> _backgroundPlugin() async {
  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('ic_stat_movezo'),
    ),
  );
  await _createChannels(plugin);
  return plugin;
}

/// Whether the notification with [tag] and [title] is the one the system
/// showed for a push titled [pushTitle].
@visibleForTesting
bool isSystemCopyOfPush({
  required String? tag,
  required String? title,
  required String? pushTitle,
}) => (tag?.startsWith('FCM-Notification') ?? false) && title == pushTitle;

/// Removes the system's plain notification once the app's own is up. Looks
/// twice, as the system may post it a moment later.
Future<void> _removeSystemCopy(
  FlutterLocalNotificationsPlugin plugin,
  String? pushTitle,
) async {
  final android = plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();
  try {
    for (var look = 0; look < 2; look++) {
      if (look > 0) await Future<void>.delayed(const Duration(seconds: 2));
      for (final shown in await android?.getActiveNotifications() ?? const []) {
        final id = shown.id;
        if (id != null &&
            isSystemCopyOfPush(
              tag: shown.tag,
              title: shown.title,
              pushTitle: pushTitle,
            )) {
          await plugin.cancel(id: id, tag: shown.tag);
        }
      }
    }
  } catch (error) {}
}

Future<void> _showBackgroundDataNotification(RemoteMessage message) async {
  final plugin = await _backgroundPlugin();
  final event = DriverEvent.of(message.data);
  // A shifting request rings like a new request.
  final rings = event?.isShiftingRequest ?? false;
  final category = PushNotificationPayload.category(message.data);
  RequestNotificationContent? request;
  if (category == 'new_request') {
    final prepared = await prepareRequestNotification(message.data);
    if (prepared == null) return;
    request = prepared.content;
  }
  // A data message with nothing to say (a silent sync) shows nothing.
  if (category != 'new_request' &&
      event == null &&
      message.notification == null &&
      '${message.data['title'] ?? ''}${message.data['body'] ?? ''}'.isEmpty) {
    return;
  }
  final details = notificationDetailsFor(
    rings ? 'new_request' : category,
    await DriverSettings.load(),
    request: request,
  );
  if (details == null) return;
  final system = message.notification;
  // The socket may have announced this event already.
  if (category != 'new_request' &&
      event != null &&
      !await AppPreferences.claimEventAlert(event.key)) {
    return;
  }
  // The socket may have alerted this request already.
  if (category == 'new_request' &&
      !await AppPreferences.claimRequestAlert(
        PushNotificationPayload.extractLoadId(message.data),
      )) {
    if (system != null) await _removeSystemCopy(plugin, system.title);
    return;
  }
  // A new request in the background: the app's own popup over other apps
  // (when allowed) instead of a banner; the notification then only rings.
  var notificationDetails = details;
  if (category == 'new_request' &&
      await RequestOverlay.show(request, message.data)) {
    notificationDetails =
        notificationDetailsFor(
          'new_request',
          await DriverSettings.load(),
          request: request,
          overlayShown: true,
        ) ??
        details;
  }
  await plugin.show(
    id: rings ? _requestNotificationId : _notificationId(category, message),
    title:
        request?.title ??
        message.notification?.title ??
        message.data['title']?.toString() ??
        event?.title ??
        'New trip request',
    body:
        request?.summary ??
        message.notification?.body ??
        message.data['body']?.toString() ??
        event?.message ??
        'A new delivery request is available.',
    notificationDetails: notificationDetails,
    payload: jsonEncode(message.data),
  );
  if (system != null) await _removeSystemCopy(plugin, system.title);
}

class PushNotificationService {
  PushNotificationService._() {
    AppPreferences.sessionEnded.addListener(_forgetSignedOutUser);
  }

  static final PushNotificationService instance = PushNotificationService._();

  FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();
  final DeviceRegistrationService _registrationService =
      DeviceRegistrationService();
  final StreamController<Map<String, dynamic>> _offerController =
      StreamController<Map<String, dynamic>>.broadcast();

  AppLifecycleListener? _resumeListener;
  StreamSubscription<String>? _tokenSubscription;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;
  Map<String, dynamic>? _pendingOffer;
  bool _initialized = false;
  bool _isRegistering = false;
  String? _queuedToken;

  Stream<Map<String, dynamic>> get offerMessages => _offerController.stream;

  final StreamController<Map<String, dynamic>> _flexController =
      StreamController<Map<String, dynamic>>.broadcast();

  /// Flex 15 pushes, received in the foreground or tapped from the tray.
  Stream<Map<String, dynamic>> get flexMessages => _flexController.stream;

  final StreamController<PushNotice> _noticeController =
      StreamController<PushNotice>.broadcast();

  /// Notifications received while the app is open, to show as popups.
  Stream<PushNotice> get notices => _noticeController.stream;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    await _localNotifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_movezo'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: false,
          requestBadgePermission: false,
          requestSoundPermission: false,
        ),
      ),
      onDidReceiveNotificationResponse: handleNotificationResponse,
    );

    await _createChannels(_localNotifications);

    // While the app is open the popup is the notification: iOS shows no
    // banner of its own on top of it.
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: true,
      sound: true,
    );

    _foregroundSubscription = FirebaseMessaging.onMessage.listen(
      handleForegroundMessage,
    );
    _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
      (message) => _handleNotificationOpen(message.data),
    );
    _tokenSubscription = _messaging.onTokenRefresh.listen(
      (token) => _registerToken(token),
      onError: (Object error) {},
    );

    final localLaunch = await _localNotifications
        .getNotificationAppLaunchDetails();
    final launch = localLaunch?.notificationResponse;
    if (localLaunch?.didNotificationLaunchApp == true && launch != null) {
      handleNotificationResponse(launch);
    }

    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      _handleNotificationOpen(initialMessage.data);
    }

    // The popup over other apps leaves its answer here, and goes away once
    // the driver is back in the app.
    _resumeListener?.dispose();
    _resumeListener = AppLifecycleListener(
      onResume: () => unawaited(_takeOverlayAnswer()),
    );
    unawaited(_takeOverlayAnswer());
  }

  /// Carries out Accept / View Detail tapped in the popup over other apps,
  /// as if tapped on the request's notification.
  Future<void> _takeOverlayAnswer() async {
    if (kIsWeb || !Platform.isAndroid) return;
    try {
      await RequestOverlay.hide();
      final stored = await AppPreferences.takePendingOverlayAction();
      if (stored == null) return;
      final decoded = jsonDecode(stored);
      if (decoded is! Map) return;
      final at = DateTime.fromMillisecondsSinceEpoch(
        int.tryParse('${decoded['at']}') ?? 0,
      );
      // An answer from long ago is not carried out.
      if (DateTime.now().difference(at) > const Duration(minutes: 2)) return;
      final push = decoded['push'] is Map
          ? Map<String, dynamic>.from(decoded['push'] as Map)
          : <String, dynamic>{};
      final loadId = '${decoded['loadId'] ?? ''}';
      if (loadId.isNotEmpty) push.putIfAbsent('loadId', () => loadId);
      final accept = decoded['action'] == 'accept';
      handleNotificationResponse(
        NotificationResponse(
          notificationResponseType: accept
              ? NotificationResponseType.selectedNotificationAction
              : NotificationResponseType.selectedNotification,
          actionId: accept ? acceptRequestAction : null,
          payload: jsonEncode(push),
        ),
      );
    } catch (error) {}
  }

  /// Requests permission and upserts the current FCM token for a signed-in
  /// driver. Safe to call after login and again on every app launch.
  Future<void> activateForSignedInUser() async {
    final accessToken = await AppPreferences.getAccessToken();
    if (accessToken == null || accessToken.trim().isEmpty) return;
    // Login can finish before startup has initialised Firebase: wait for it
    // (instead of skipping, which left the phone unregistered for push).
    for (var i = 0; i < 40 && Firebase.apps.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    // Still unavailable (failed startup, tests); login must not crash.
    if (Firebase.apps.isEmpty) return;

    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );
    AppLog.push('permission: ${settings.authorizationStatus}');
    if (settings.authorizationStatus == AuthorizationStatus.denied) {
      // Still registered: popups in the open app need no permission, and
      // banners start once the driver allows them in the phone's settings.
    }

    if (!kIsWeb && Platform.isAndroid) {
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestNotificationsPermission();
      // Right after the notification permission: the driver allows
      // full-screen notifications (new-request popup over the lock screen).
      // Android 14+ opens that permission's own page. On Android 11-13 the
      // permission is granted at install, but phones such as Realme/Oppo
      // keep their own switch in the app's notification settings, so those
      // are opened once.
      await _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >()
          ?.requestFullScreenIntentPermission();
      await _askFullScreenOnOlderAndroid();
      // Once: the page where "Display over other apps" is allowed, so the
      // request popup can show over any app.
      await RequestOverlay.askOnce();
    }

    if (!kIsWeb && Platform.isIOS) {
      final hasApnsToken = await _waitForApnsToken();
      if (!hasApnsToken) {
        return;
      }
    }

    final token = await _messaging.getToken();
    AppLog.push('FCM token ${token == null ? 'missing' : 'received'}');
    if (token == null || token.trim().isEmpty) {
      return;
    }
    await _registerToken(token);
  }

  /// Drops the signed-out account's offer, shown notifications and scheduled
  /// reminders (jobs, vehicle expiry).
  void _forgetSignedOutUser() {
    _pendingOffer = null;
    _queuedToken = null;
    unawaited(_cancelAllNotifications());
  }

  Future<void> _cancelAllNotifications() async {
    try {
      await _localNotifications.cancelAll();
    } catch (error) {}
  }

  Map<String, dynamic>? takePendingOffer() {
    final value = _pendingOffer;
    _pendingOffer = null;
    return value;
  }

  Future<void> _askFullScreenOnOlderAndroid() async {
    try {
      const asked = 'full_screen_notification_asked';
      if (await AppPreferences.getFlag(asked)) return;
      final sdk = await const MethodChannel(
        'movezo/device',
      ).invokeMethod<int>('sdkInt');
      if (sdk == null || sdk >= 34 || sdk < 30) return;
      await AppPreferences.setFlag(asked, true);
      await const AndroidIntent(
        action: 'android.settings.APP_NOTIFICATION_SETTINGS',
        arguments: {'android.provider.extra.APP_PACKAGE': 'com.movezo.partner'},
        flags: [Flag.FLAG_ACTIVITY_NEW_TASK],
      ).launch();
    } catch (error) {
      AppLog.error('full-screen settings', error);
    }
  }

  Future<bool> _waitForApnsToken() async {
    for (var attempt = 0; attempt < 12; attempt++) {
      final token = await _messaging.getAPNSToken();
      if (token != null && token.isNotEmpty) return true;
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    return false;
  }

  Future<void> _registerToken(String token) async {
    if (_isRegistering) {
      // A refresh arriving mid-request must not be lost.
      _queuedToken = token;
      return;
    }
    final accessToken = await AppPreferences.getAccessToken();
    if (accessToken == null || accessToken.trim().isEmpty) return;
    _isRegistering = true;
    try {
      final packageInfo = await PackageInfo.fromPlatform();
      // The API accepts android, ios or web.
      final platform = kIsWeb
          ? 'web'
          : Platform.isIOS
          ? 'ios'
          : 'android';
      final registration = DriverDeviceRegistration(
        token: token,
        platform: platform,
        deviceId: await AppPreferences.getOrCreateInstallationId(),
        appVersion: packageInfo.version,
        deviceName: platform == 'ios'
            ? 'iOS driver device'
            : 'Android driver device',
      );
      // Retry a few times: a failed call left the phone with no push.
      for (var attempt = 1; ; attempt++) {
        try {
          await _registrationService.register(registration);
          break;
        } catch (_) {
          if (attempt >= 3) rethrow;
          await Future<void>.delayed(Duration(seconds: 3 * attempt));
        }
      }
    } catch (_) {
    } finally {
      _isRegistering = false;
    }
    final queued = _queuedToken;
    _queuedToken = null;
    if (queued != null && queued != token) await _registerToken(queued);
  }

  /// A push while the app is open: shown as a popup over the current screen,
  /// with no system notification as well.
  @visibleForTesting
  Future<void> handleForegroundMessage(RemoteMessage message) async {
    AppLog.push(
      'foreground message ${message.messageId}: data=${message.data} '
      'notification=${message.notification?.title}',
    );
    final data = PushNotificationPayload.normalize(message.data);
    if (PushNotificationPayload.isFlex(data)) _flexController.add(data);
    if (PushNotificationPayload.isLoadOffer(data) &&
        PushNotificationPayload.extractLoadId(data).isNotEmpty) {
      // The request popup shows it, once however often it arrives.
      _publishOffer(data);
      return;
    }
    final notice = PushNotice.from(
      data: message.data,
      messageId: message.messageId,
      title: message.notification?.title,
      body: message.notification?.body,
    );
    if (notice == null) return;
    final token = await AppPreferences.getAccessToken();
    if (token == null || token.isEmpty) return;
    // The driver's notification settings (categories).
    if (!(await DriverSettings.load()).allows(notice.category)) return;
    // The socket may have shown this event already.
    final event = DriverEvent.of(message.data);
    if (event != null && !await AppPreferences.claimEventAlert(event.key)) {
      return;
    }
    _noticeController.add(notice);
  }

  /// Shows a banner for a socket event; tests pass their own.
  @visibleForTesting
  Future<void> Function(DriverEvent event, NotificationDetails details)?
  showEventBanner;

  /// A server event from the socket: a popup while the app is open, else a
  /// banner. New requests have their own popup and banner. A shifting
  /// request opens its screen when the app is open, so only its banner is
  /// needed. [explainedOnScreen]: what is showing already says it.
  Future<void> handleSocketEvent(
    String name,
    Map<String, dynamic> data, {
    bool explainedOnScreen = false,
    bool? appOpen,
  }) async {
    final event = DriverEvent.of(data, event: name);
    if (event == null) return;
    try {
      final token = await AppPreferences.getAccessToken();
      if (token == null || token.isEmpty) return;
      final open = appOpen ?? _isAppOpen();
      final settings = await DriverSettings.load();
      // A request is never switched off with the other job updates.
      final category = event.isShiftingRequest
          ? 'new_request'
          : PushNotificationPayload.category({'event': name});
      if (!settings.allows(category)) return;
      // Claimed even when the screen says it, so the push stays quiet too.
      if (!await AppPreferences.claimEventAlert(event.key)) return;
      if (open && (explainedOnScreen || event.isShiftingRequest)) return;
      if (open) {
        _noticeController.add(
          PushNotice(
            id: '${event.key}|${DateTime.now().microsecondsSinceEpoch}',
            title: event.title,
            message: event.message,
            category: category,
            event: event.name,
            data: {...data, 'event': name},
          ),
        );
        return;
      }
      final details = notificationDetailsFor(category, settings);
      if (details == null) return;
      final show = showEventBanner;
      if (show != null) return await show(event, details);
      await _localNotifications.show(
        id: event.isShiftingRequest
            ? _requestNotificationId
            : _eventNotificationId(event.key),
        title: event.title,
        body: event.message,
        notificationDetails: details,
        payload: jsonEncode({...data, 'event': name}),
      );
    } catch (error) {}
  }

  /// Notifies of a new request from the socket, which brings no
  /// notification of its own, in the foreground and the background. With the
  /// [offer], the notification shows its details and tapping it opens the
  /// request. Follows the driver's sound/vibration settings.
  ///
  /// Android rings the phone's default ringtone on repeat. iOS can't repeat
  /// a notification sound: it notifies once, and only with an [offer].
  Future<void> startRequestRing([Map<String, dynamic>? offer]) async {
    if (kIsWeb || !(Platform.isAndroid || (Platform.isIOS && offer != null))) {
      return;
    }
    try {
      final request = offer == null
          ? null
          : RequestNotificationContent.fromOffer(offer);
      final appOpen = _isAppOpen();
      AppLog.push('request ring: appOpen=$appOpen offer=${offer?['loadId']}');
      final details = notificationDetailsFor(
        'new_request',
        await DriverSettings.load(),
        request: request,
        appOpen: appOpen,
      );
      if (details == null) return;
      final loadId = offer?['loadId']?.toString() ?? '';
      // In the background the push may have put up this banner already.
      final fresh = await AppPreferences.claimRequestAlert(loadId);
      if (!appOpen && !fresh) return;
      var shownDetails = details;
      if (!appOpen &&
          await RequestOverlay.show(request, {
            'event': 'load:offer',
            'loadId': loadId,
          })) {
        shownDetails =
            notificationDetailsFor(
              'new_request',
              await DriverSettings.load(),
              request: request,
              overlayShown: true,
            ) ??
            details;
      }
      await _localNotifications.show(
        id: _requestNotificationId,
        title: request?.title ?? 'New trip request',
        body: request?.summary ?? 'A new delivery request is available.',
        notificationDetails: shownDetails,
        // Always a payload: without one a tap on the banner does nothing.
        payload: jsonEncode({
          'event': 'load:offer',
          if (loadId.isNotEmpty) 'loadId': loadId,
        }),
      );
    } catch (error) {}
  }

  /// Stops the ringing and clears the notification once the request is
  /// accepted, rejected or closed.
  Future<void> stopRequestRing() async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      unawaited(RequestOverlay.hide());
      await _localNotifications.cancel(id: _requestNotificationId);
    } catch (error) {}
  }

  /// The driver tapped one of the app's notifications, or one of its
  /// buttons.
  @visibleForTesting
  void handleNotificationResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.trim().isEmpty) return;
    // DA-20: "Tap to start navigation" on a pickup reminder.
    if (ScheduledJobReminders.handleTap(payload)) return;
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) return;
      final action = response.actionId;
      _handleNotificationOpen({
        ...Map<String, dynamic>.from(decoded),
        if (action == acceptRequestAction || action == rejectRequestAction)
          requestActionKey: action,
      });
    } on FormatException {}
  }

  void _handleNotificationOpen(Map<String, dynamic> source) {
    final data = PushNotificationPayload.normalize(source);
    if (PushNotificationPayload.isLoadOffer(data)) _publishOffer(data);
    if (PushNotificationPayload.isFlex(data)) _flexController.add(data);
    // Any other notification opens the screen it is about.
    NotificationRouter.open(data);
  }

  void _publishOffer(Map<String, dynamic> data) {
    if (_offerController.hasListener) {
      _offerController.add(data);
    } else {
      _pendingOffer = data;
    }
  }

  Future<void> dispose() async {
    await _tokenSubscription?.cancel();
    await _foregroundSubscription?.cancel();
    await _openedSubscription?.cancel();
    await _offerController.close();
    await _flexController.close();
    await _noticeController.close();
  }
}
