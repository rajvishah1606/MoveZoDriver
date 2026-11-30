# Movezo Partner app: architecture overview

Static reading of branch `feature/movezo-partner-complete-engineering-audit` (commit `64af60c`), 30 Nov 2026. Nothing was built or run. Paths are relative to the repo root. Companion defect list: [partner-app-audit.md](partner-app-audit.md).

## 1. Snapshot

| Item | Value |
|---|---|
| Dart package | `movezodriver` (`pubspec.yaml:1`), version `1.0.0+1` (`pubspec.yaml:19`) |
| SDK constraint | `sdk: ^3.12.0` (`pubspec.yaml:22`) |
| Size | 280 Dart files, about 71,000 lines under `lib/` |
| Tests | `test/` holds only `widget_test.dart`. Many comments say "tests pass their own", but no other tests are in this repo |
| Key packages | `provider`, `http`, `socket_io_client`, `shared_preferences`, `easy_localization`, `geolocator`, `google_maps_flutter` + `flutter_map`, `firebase_messaging` + `flutter_local_notifications`, `razorpay_flutter`, `flutter_inappwebview`, `camera`, `image_picker` |
| Vendored | `third_party/flutter_inappwebview_android` (see section 15) |

## 2. Entry point and startup

- `lib/main.dart:39` `main()` initialises EasyLocalization, picks the saved, device or English locale (`main.dart:43-50`), then `runApp` with a `MultiProvider` (`main.dart:61-111`).
- Firebase and push are set up after the first frame (`main.dart:116-133`), with a 15 s timeout each.
- `MyApp` (`main.dart:135`) wraps `MaterialApp` in `AppPaletteScope` → `DriverRequestOverlay` (job-offer popups above every route) → `NotificationPopupHost`. The `MaterialApp.title` is still `"Flutter Demo"` (`main.dart:150`).
- Initial route `/` = `StartingScreen` (`lib/core/routes/app_pages.dart:25,28`). It:
  1. checks only for an **access token** (`lib/screens/starting/screen/starting_screen.dart:80-81`);
  2. if signed out, shows the logo for 5 s, then onboarding (`SplashScreen`) and login;
  3. if signed in, calls `screenToResume()` (`lib/screens/orders/screens/order_navigation.dart:29-37`) with an 8 s timeout (`starting_screen.dart:25,83-92`), pushes Home (`DriverShellScreen`) and, if a job is live, the trip screen on top in the same frame (`starting_screen.dart:72-77`).
- Home (`lib/screens/driver/screens/driver_home_screen.dart:66-86`) then loads the profile, sets the online state, opens the socket, and tries once more to resume a live trip (`driver_home_screen.dart:108-146`).

## 3. Routes (`lib/core/routes`)

- `app_routes.dart` declares 28 route names. `app_pages.dart:27-60` maps only 20. `orders`, `liveTracking`, `epodInvoice`, `rateTrip`, `pickUpLocationSave`, `dropLocationSave`, `officeShifting` and `homeShifting` are declared but commented out in the map.
- `Routes.driverHome` and `Routes.dashboard` both build `DriverShellScreen` (`app_pages.dart:32,50`).
- `Routes.driverPayment` builds `DriverPaymentScreen` with `DriverDelivery.sample` data (`app_pages.dart:31`, `lib/screens/driver/screens/driver_payment_screen.dart:13`). Nothing in `lib/` navigates to it.
- The trip flow doesn't use named routes. Each step pushes a `MaterialPageRoute` (Pickup direction → Pickup OTP → Loading checklist → Live tracking → [Unload checklist] → Receiver OTP → Delivery/ePOD → Payment → Home).
- `AppNavigator.navigatorKey` (`app_navigator.dart:4`) is the global navigator. Offer popups, the 401 dialog and push taps use it.

## 4. State management

`provider` `ChangeNotifier`s, all created once in `main.dart:62-97`:

| Provider | Role |
|---|---|
| `LoginProvider`, `OtpProvider`, `SignupProvider` | Auth |
| `KycProvider`, `BankDetailsProvider`, `BusinessDetailsProvider`, `ProfileProvider`, `VehicleProvider` | Onboarding and profile |
| `DriverSocketProvider` | Socket.IO `/driver`, offers, trip statuses, shifting sub-provider |
| `TripProvider` | Active trip, order history, every trip step API, resume stage, detention, pickup OTP attempts |
| `Flex15Provider` | Flex 15 rules, opt-in and strikes |
| `DriverHomeProvider` | Online/offline, GPS tracking, suspension. Linked to `TripProvider` by a listener in `main.dart:74-92`, which follows `trackableTripId` |
| `WalletProvider`, `DailyPerformanceProvider` | Wallet, dues, today's stats |
| `SavedAddressesProvider`, `TeamProvider` | In-memory **sample** repositories (see the audit) |

Screen-local providers: `SplashProvider`, `ActiveSearchProvider` (job board), `TripChatProvider`.

Every provider listens to `AppPreferences.sessionEnded` (`lib/core/services/shared_preferences.dart:547`) and clears itself on logout or expiry.

## 5. API layer

- Base URL `https://api.movezo.in/api/v3`. Socket base `https://api.movezo.in`. Image base is an S3 bucket (`lib/core/constants/api_endpoints.dart:3-8`). There are no build flavours. The ngrok dev URL is commented out at `api_endpoints.dart:10-13`.
- Two helpers build `/api/v3` URLs by hand: `pickupOtpV2` (`api_endpoints.dart:227-228`) and `privacyPolicy` (`:179`). Despite its name, `pickupOtpV2` resolves to v3.
- `ApiService` (`lib/core/services/api_service.dart`) is a stateless wrapper over `package:http`:
  - `get`, `post`, `patch`, `put` and `delete`, plus multipart POST, PATCH and PUT, `getOptional`/`postOptional` (401 doesn't log out) and `getPrivateDocument`.
  - Bearer token comes from `AppPreferences.getAccessToken()` (`api_service.dart:60-79`).
  - Status codes are mapped to `ApiException(message = server text)` (`api_service.dart:103-176`). A 401 calls `AuthSessionManager.handleUnauthorized()` only when the call was authenticated. A 403 `DRIVER_ONBOARDING_INCOMPLETE` is broadcast to take the driver offline (`api_service.dart:128-134`).
  - Only `getPrivateDocument` has a timeout (`api_service.dart:28,39`). No other call does.
  - Debug-only request and response logging goes through `ApiResponseLogger`, which redacts some keys.
- Repositories and services over `ApiService`:
  - `lib/core/services/*`: device registration, tracking share, Surepass KYC, Razorpay payment, trip details, request notification.
  - `lib/screens/*/data/*`: wallet, bids, notifications, referral, settings, trip feedback.
- **Where HTTP is called outside `ApiService`:**
  - `lib/core/services/road_route_service.dart:208-215`: Google Directions API from the device, with an embedded key. The OSRM public demo server is the fallback (`road_route_service.dart:53,295`).
  - `lib/core/services/ifsc_lookup_service.dart:19-33`: `ifsc.razorpay.com`.
  - `lib/screens/kyc/screens/digilocker_sdk_screen.dart:87,95`: Surepass DigiLocker SDK pages in a WebView.
- **Screens or widgets that call the API directly, not through a provider or repository:**
  - `lib/screens/trip_module/screens/post_delivery_payment_screen.dart:399-411`: `ApiService().post(tripPaymentReceived)`.
  - `lib/screens/trip_module/screens/epod_pdf.dart:24`: `ApiService().getPrivateDocument(...)`.
  - `lib/core/services/trip_details_service.dart:7`: a top-level function `fetchTripDetails` with a new `ApiService()`, used by the payment screen.
  - No screen imports `package:http` directly.

## 6. Authentication

- **Login:** phone → `POST /auth/otp/request` → `POST /auth/otp/verify` with `{phone, otp, deviceId}` (`lib/screens/otp/provider/otp_provider.dart:107-138`). `deviceId` is a random install UUID (`shared_preferences.dart:282-291`).
- **Token storage:** `accessToken` and `refreshToken` sit in plain `SharedPreferences` (`shared_preferences.dart:17-18,90-113`). `flutter_secure_storage` isn't used.
- **Refresh token:** it is stored but never used. There's no refresh call anywhere, and `AppPreferences.isLoggedIn()` (the only reader, `shared_preferences.dart:573-576`) is never called.
- **401 handling:** `AuthSessionManager.handleUnauthorized` (`lib/core/services/auth_session_manager.dart:18-57`) clears the whole session, including trip progress and the pending payment. It then shows "Session expired" and sends the driver to Login.
- **Logout:** `ProfileProvider.logout()` only clears local storage (`lib/screens/profile/provider/profile_provider.dart:801`). `ApiEndpoints.logout` is defined (`api_endpoints.dart:164`) but never called, and the FCM device isn't unregistered.
- **Debug token print:** in debug builds the access token is printed by `AppPreferences.debugPrintAccessToken` (`shared_preferences.dart:85-88`), on save and at every cold start (`starting_screen.dart:39`).

## 7. Realtime: Socket.IO

- `DriverSocketService.connect` (`lib/core/services/driver_socket_service.dart:58-182`) opens namespace `/driver`, websocket only. The token goes both in the `Authorization` header and in `auth.token`, and it is captured once at connect time (`:70-88`). It reconnects every 1-5 s.
- The socket is opened by Home when the driver is online (`driver_home_screen.dart:218,303`) and closed when offline or on logout.

| Event (server → app) | Handled in | Effect |
|---|---|---|
| `load:offer`, `load:new` | `driver_socket_provider.dart:236-243,319-387` | Fetches `GET /loads/{id}/offer`, then `DriverRequestOverlay` shows the popup |
| `booking:status` | `driver_socket_provider.dart:225-234` | Legacy path, also fetches the offer |
| `load:accepted`, `load:unavailable`, `load:cancelled` | `driver_socket_provider.dart:195-216` | Dismiss the open offer (taken, expired or cancelled). `load:cancelled` also marks an accepted job cancelled for `TripFlowLock` |
| `trip:status` | `driver_socket_provider.dart:264-306` and chat | Per-trip status cache used by trip screens and order lists |
| `delivery:otp` | `receiver_verification_screen.dart:44-54` | Refreshes the active trip only |
| `chat:joined`, `chat:message`, `chat:read`, `chat:closed` | `trip_chat_provider.dart` | Trip chat. The app emits `chat:join` and `chat:send` with ack and a 12 s timeout |
| `shifting:*`, `home-shifting:*` | `ShiftingDriverProvider` | Office/home shifting offers (outside launch scope) |
| `flex.job_offer`, `flex.hold_started`, `flex.hold_tick`, `flex.order_added`, `flex.matched`, `flex.window_expired`, `flex.send_now`, `flex.zone_warning`, `flex.strike`, `flex.pair_changed` | `driver_socket_service.dart:162-180` | Put on a stream that **nothing subscribes to** |
| `pong` | ignored | App emits `ping` on connect |

- Every event is also passed to `PushNotificationService.handleSocketEvent` for in-app banners (`driver_socket_provider.dart:34-48`).
- The `/realtime` namespace for UPI payment confirmation is declared (`api_endpoints.dart:137`), but its only user is commented out in the payment screen (`HIDDEN(upi)`).

## 8. Push notifications

- FCM via `PushNotificationService` (`lib/core/services/push_notification_service.dart`, 815 lines):
  - background handler `firebaseMessagingBackgroundHandler` (`:274-298`);
  - foreground handling (`:627-650`);
  - token registration to `POST /users/me/device` (`device_registration_service.dart`).
- Android channels: several new-request "ring" channels, one per sound and vibration choice, plus an updates channel (`push_notification_service.dart:46-152`). The default FCM channel is `movezo_trip_requests_ring` (`android/app/src/main/AndroidManifest.xml:61-63`).
- Load offers that arrive by push go through `DriverSocketProvider.handlePushOffer`, the same REST lookup as the socket. Duplicate socket and push copies are dropped through `AppPreferences.claimRequestAlert`/`claimEventAlert` (`shared_preferences.dart:146-189`) and the 60 s `_closed` map in the overlay.
- Local scheduled notifications:
  - scheduled-job reminders T-30 and T-10 (`scheduled_job_reminders.dart`, scheduled from `trip_provider.dart:413-416`);
  - vehicle document expiry reminders.
  - A boot receiver re-arms them (`AndroidManifest.xml:46-55`).

## 9. Location tracking

All tracking lives in `DriverHomeProvider` (`lib/screens/driver/provider/driver_home_provider.dart`).

| Feed | Endpoint | Frequency | Code |
|---|---|---|---|
| Online status and position | `POST /users/me/location {lat,lng,heading,isOnline}` | Position stream with `distanceFilter` 10 m and Android interval 15 s. Sent when ≥15 s or ≥50 m since the last send. A heartbeat checks every 60 s | `:55-62,492-508,527-547,581-629` |
| Active trip GPS | `POST /tracking/{tripId}/location {latitude,longitude,heading,speedKph,etaMinutes,accuracyMeters}` | Dart `Timer` every 15 s with a fresh `getCurrentPosition`, **only while the driver is online** | `:66,337-407` |
| ETA for the trip feed | Google Directions, falling back to OSRM, falling back to a straight line | Each trip post (every 15 s) | `:411-426` |
| Arrival gate | Local only: geolocator stream (5 m filter) plus a 10 s refresh. Radius is 150 m for both pickup and drop | While the arrival screen is open | `lib/screens/trip_module/widgets/arrival_gate.dart:38-48,88-166` |

- **Background:** on Android, geolocator's foreground service (type `location`, declared in the plugin manifest) runs with the "You're online" ongoing notification (`driver_home_provider.dart:496-506`). On iOS, background location is allowed (`ios/Runner/Info.plist:78-81`). The service only exists while the Flutter process is alive and the driver is online.
- **After restart:** nothing restarts tracking after a reboot or force-stop until the app is opened and Home runs `_loadDriverProfile` (`driver_home_screen.dart:209-219`).

## 10. Local persistence

Only `SharedPreferences`, through `AppPreferences` (`lib/core/services/shared_preferences.dart`). There is no database or secure storage.

| Key | Content | Cleared on logout? |
|---|---|---|
| `access_token`, `refresh_token`, `user_data` | Session | yes |
| `driver_is_online`, `driver_stop_after_job`, `driver_suspended_until`, `driver_awaiting_vehicle` | Availability | yes, except `driver_stop_after_job` |
| `trip_progress` | Last trip step per trip id (`TripResumeStage` name) | yes |
| `trip_delivery_otp` | **Delivery OTP per trip** in plain text | yes |
| `trip_pickup_arrived_at`, `trip_detention` | Pickup arrival time and waiting clock per trip | **no** |
| `pending_payment_collection` | Delivered trip waiting for "Received", with the full offer data | yes |
| `received_payment_trips`, `trip_stop_progress` | Payments marked received; multi-stop progress | `received_payment_trips` **no**, `trip_stop_progress` yes |
| `capacity_share`, `driver_settings` | Home card and settings | yes |
| `language_code`, `language_selected`, `onboarding_seen`, `firebase_installation_id` | Device | no (intended) |
| `last_request_alert`, `recent_event_alerts` | Dedup of socket and push alerts | no |

## 11. Localization

- `easy_localization` with `assets/translations/{en,hi,gu}.json`, 1,861 keys each. Supported locales are en, hi and gu (`main.dart:43-58`).
- Two styles are mixed:
  1. `'key'.tr()`.
  2. English literals passed to `AppLocalizedText`. These are translated at display time only if the literal is in the 815-line map `lib/core/utlis/ui_text_keys.dart` (`lib/core/widgets/app_localized_text.dart:66-96`). Literals that aren't in the map (for example the whole Flex 15 screen) stay English in Hindi and Gujarati.
- `scripts/audit_localization.py` is a read-only scanner for `Text(` vs `AppLocalizedText(`.
- Server messages (`ApiException.message`) are shown as sent, untranslated.

## 12. Theme

- `MovezoTheme.light`/`.dark` (`lib/core/theme/app_theme.dart:11-14`), with `themeMode` following the system (`main.dart:37,159`).
- Dark colours are derived algorithmically from the light Figma colours (`lib/core/theme/app_palette.dart:22-60`). Widgets call `themed(0x...)`.
- Fonts: Satoshi, with Noto Sans Devanagari and Gujarati as fallbacks for Hindi, Gujarati and the ₹ sign (`pubspec.yaml:84-115`).

## 13. Assets and design folders

- `assets/`: 17 MB in all. `images/` has 66 files, `icons_svg/` 10, `fonts/` 20, `translations/` 3. All are declared in `pubspec.yaml:78-82`.
- `design/driver/`: 40 MB, 70 Figma PNG exports plus `_figma_layout.xml`. It is committed to git but not bundled in the app.
- `android/build/reports/problems/problems-report.html` is a committed build artefact.

## 14. Platform configuration

### Android (`android/app/build.gradle.kts`, `android/app/src/main/AndroidManifest.xml`)

| Item | Value |
|---|---|
| `namespace` / `applicationId` | `com.movezo.partner` (`build.gradle.kts:9,21`). `MainActivity.kt` sits in folder `kotlin/com/movezo/app/` but declares `package com.movezo.partner` |
| `minSdk` / `targetSdk` / `compileSdk` | Inherited from the Flutter SDK (`flutter.minSdkVersion` etc., `build.gradle.kts:10,24-25`). Not pinned in the repo |
| `versionCode` / `versionName` | From `pubspec.yaml` `1.0.0+1`. Every build so far reports 1.0.0 (1) |
| Release signing | **Signed with the debug keystore**: `signingConfig = signingConfigs.getByName("debug")` (`build.gradle.kts:30-34`) |
| Shrinking | ProGuard files listed, with Razorpay keep rules (`proguard-rules.pro`). `isMinifyEnabled` isn't set in the file |
| Permissions | `INTERNET`, `CAMERA`, `ACCESS_FINE_LOCATION`, `ACCESS_COARSE_LOCATION`, `POST_NOTIFICATIONS`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `WAKE_LOCK`, `RECEIVE_BOOT_COMPLETED` (`AndroidManifest.xml:2-14`). No `ACCESS_BACKGROUND_LOCATION`, by design (foreground service) |
| Foreground service type | `location`, from the geolocator plugin's own manifest (`GeolocatorLocationService`). The app manifest declares no service |
| Google Maps key | Hard-coded in `AndroidManifest.xml:64-66` (value not reproduced here) |
| Firebase | `android/app/google-services.json` is committed |
| Plugins (`settings.gradle.kts:21-24`) | AGP 8.11.1, Kotlin 2.3.20, google-services 4.4.4 |
| Native code | `MainActivity.kt` adds an ML Kit face-detection channel `movezo/face_check` for the profile photo |

### iOS (brief)

- Background modes `location` and `remote-notification` (`ios/Runner/Info.plist:78-81`). Usage strings for location are present.
- A Google Maps key is hard-coded in `ios/Runner/AppDelegate.swift:15`. `GoogleService-Info.plist` is committed.

## 15. `third_party/`

`third_party/flutter_inappwebview_android` is a copy of `flutter_inappwebview_android` 1.1.3 used through `dependency_overrides` (`pubspec.yaml:71-74`). According to `third_party/flutter_inappwebview_android/MOVEZO_PATCH.md`, only its `android/build.gradle` changes, to use `proguard-android-optimize.txt`, because AGP 9 rejects `proguard-android.txt`. The project currently pins AGP 8.11.1, so check whether the override is still needed after the SDK upgrade.

## 16. Folder map (`lib/`)

```
lib/
  main.dart
  core/
    constants/   api_endpoints, colours, fonts, images, strings (app_strings.dart unused)
    routes/      app_navigator, app_pages, app_routes
    services/    api_service, auth_session_manager, shared_preferences (AppPreferences),
                 driver_socket_service, push_notification_*, road_route_service, …
    theme/       app_palette, app_palette_scope, app_theme
    utils/       5 helpers (image url, state codes, names, phone, vehicle label)
    utlis/       4 helpers (misspelt duplicate folder: ui_text_keys, input_validators used;
                 utlis.dart, localization_extension.dart unused)
    widgets/     shared Movezo widgets
  screens/       active_search (job board), driver (home, shell, overlay, offer popup),
                 trip_module (all trip steps), orders, wallet, payout, kyc, vehicle,
                 profile, settings, flex15, notifications, referral, saved_addresses,
                 team, shifting, login, otp, signup, splash, starting
```
