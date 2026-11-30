import 'screens/flex15/flex15_provider.dart';
import 'package:movezodriver/core/theme/app_palette_scope.dart';
import 'package:movezodriver/core/widgets/app_text_scale.dart';
import 'package:movezodriver/core/widgets/app_locale_refresh.dart';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core/theme/app_theme.dart';
import 'core/services/push_notification_service.dart';
import 'core/services/shared_preferences.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart'; // ADDED: Provider package
import 'core/routes/app_navigator.dart';
import 'core/routes/app_pages.dart';
import 'screens/login/provider/login_provider.dart';
import 'screens/otp/provider/otp_provider.dart';
import 'screens/signup/provider/signup_provider.dart';
import 'screens/kyc/provider/kyc_provider.dart';
import 'screens/kyc/provider/bank_details_provider.dart';
import 'screens/kyc/provider/business_details_provider.dart';
import 'screens/profile/provider/profile_provider.dart';
import 'screens/driver/provider/driver_socket_provider.dart';
import 'screens/driver/provider/driver_home_provider.dart';
import 'screens/driver/provider/daily_performance_provider.dart';
import 'screens/trip_module/provider/trip_provider.dart';
import 'screens/vehicle/provider/vehicle_provider.dart';
import 'screens/driver/widgets/driver_request_overlay.dart';
import 'screens/notifications/widgets/notification_popup_host.dart';
import 'screens/wallet/provider/wallet_provider.dart';
import 'screens/saved_addresses/provider/saved_addresses_provider.dart';
import 'screens/team/provider/team_provider.dart';

final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier(ThemeMode.system);

Future<void> main() async {
  // Release builds print nothing: socket, push and trip logs carry customer
  // names, phones and emails, and `debugPrint` is not stripped from release.
  if (kReleaseMode) debugPrint = (String? message, {int? wrapWidth}) {};
  WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();

  const supported = ['en', 'hi', 'gu'];
  final savedLanguageCode = await AppPreferences.getLanguageCode();
  final deviceLocale = ui.PlatformDispatcher.instance.locale;
  final startLocale = supported.contains(savedLanguageCode)
      ? Locale(savedLanguageCode!)
      : supported.contains(deviceLocale.languageCode)
      ? Locale(deviceLocale.languageCode)
      : const Locale('en');

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('hi'), Locale('gu')],
      path: 'assets/translations',
      fallbackLocale: const Locale('en'),
      startLocale: startLocale,
      saveLocale: true,
      useOnlyLangCode: true,
      // INTEGRATED: MultiProvider setup wraps MyApp to manage data flows globally without bugs
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => LoginProvider()),
          ChangeNotifierProvider(create: (_) => SignupProvider()),
          ChangeNotifierProvider(create: (_) => OtpProvider()),
          ChangeNotifierProvider(create: (_) => KycProvider()),
          ChangeNotifierProvider(create: (_) => BankDetailsProvider()),
          ChangeNotifierProvider(create: (_) => BusinessDetailsProvider()),
          ChangeNotifierProvider(create: (_) => ProfileProvider()),
          ChangeNotifierProvider(create: (_) => DriverSocketProvider()),
          ChangeNotifierProvider(create: (_) => TripProvider()),
          ChangeNotifierProvider(create: (_) => Flex15Provider()),
          // Follows the active trip so its GPS is posted while online.
          ChangeNotifierProvider(
            create: (context) {
              final trips = context.read<TripProvider>();
              final home = DriverHomeProvider();
              void sync() {
                final stop = trips.trackableDestination;
                home.trackTrip(
                  trips.trackableTripId,
                  destination: stop == null
                      ? null
                      : LatLng(stop.latitude, stop.longitude),
                );
              }

              trips.addListener(sync);
              sync();
              return home;
            },
          ),
          ChangeNotifierProvider(create: (_) => VehicleProvider()),
          ChangeNotifierProvider(create: (_) => WalletProvider()),
          ChangeNotifierProvider(create: (_) => SavedAddressesProvider()),
          ChangeNotifierProvider(create: (_) => TeamProvider()),
          ChangeNotifierProvider(create: (_) => DailyPerformanceProvider()),
          // ChangeNotifierProvider(create: (_) => DashboardProvider()),
          // ChangeNotifierProvider(create: (_) => HomeProvider()),
          // ChangeNotifierProvider(create: (_) => HomeShiftingProvider()),
          // ChangeNotifierProvider(create: (_) => OrdersProvider()),
          // ChangeNotifierProvider(create: (_) => ProfileProvider()),
          // ChangeNotifierProvider(create: (_) => LanguageProvider()),
          // ChangeNotifierProvider(create: (_) => AddressProvider()),
          // ChangeNotifierProvider(create: (_) => RecentAddressProvider()),
          // ChangeNotifierProvider(create: (_) => DropLocationProvider()),
          // ChangeNotifierProvider(create: (_) => FareEstimationProvider()),
          // ChangeNotifierProvider(create: (_) => VehicleSelectionProvider()),
          // ChangeNotifierProvider(create: (_) => FindingDriverProvider()),
          // ChangeNotifierProvider(create: (_) => OfficeShiftingProvider()),
        ],
        child: const MyApp(),
      ),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(_initializeNotifications());
  });
}

Future<void> _initializeNotifications() async {
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 15));
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    await PushNotificationService.instance.initialize().timeout(
      const Duration(seconds: 15),
    );
    await PushNotificationService.instance.activateForSignedInUser();
  } catch (error, stackTrace) {
    debugPrint('[Startup] Notification initialization failed: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, mode, child) {
        return AppPaletteScope(
          mode: mode,
          child: DriverRequestOverlay(
            child: NotificationPopupHost(
              child: MaterialApp(
                navigatorKey: AppNavigator.navigatorKey,
                debugShowCheckedModeBanner: false,
                title: "Flutter Demo",

                locale: context.locale,
                supportedLocales: context.supportedLocales,
                localizationsDelegates: context.localizationDelegates,

                // Follows the phone's light/dark setting (see AppPalette).
                theme: MovezoTheme.light,
                darkTheme: MovezoTheme.dark,
                themeMode: mode,

                // Keep your initial app entry point
                initialRoute: AppPages.initialRoute,
                routes: AppPages.routes,
                builder: (context, child) =>
                    AnnotatedRegion<SystemUiOverlayStyle>(
                      value: AppPaletteScope.overlayStyle,
                      child: AppTextScale(
                        child: AppLocaleRefresh(
                          child: child ?? const SizedBox.shrink(),
                        ),
                      ),
                    ),
              ),
            ),
          ),
        );
      },
    );
  }
}
