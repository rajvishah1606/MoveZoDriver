import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/services/shared_preferences.dart';
import '../../../core/widgets/movezo_logo.dart';
import '../../driver/screens/driver_shell_screen.dart';
import '../../orders/screens/order_navigation.dart';
import '../../splash/screens/splash_screen.dart';
import '../../trip_module/provider/trip_provider.dart';

class StartingScreen extends StatefulWidget {
  const StartingScreen({super.key, this.home});

  /// Home for a signed-in driver; the app's shell by default (tests pass
  /// their own).
  final WidgetBuilder? home;

  /// How long the logo shows when there is no job to continue.
  static const logoDuration = Duration(seconds: 5);

  /// The longest the logo waits to learn about a live job; after that Home
  /// opens and resumes it once it loads.
  static const resumeTimeout = Duration(seconds: 8);

  @override
  State<StartingScreen> createState() => _StartingScreenState();
}

class _StartingScreenState extends State<StartingScreen> {
  @override
  void initState() {
    super.initState();
    _checkLoginStatus();
  }

  Future<void> _checkLoginStatus() async {
    AppPreferences.debugPrintAccessToken(await AppPreferences.getAccessToken());
    var logoShown = false;
    final logo = Future<void>.delayed(
      StartingScreen.logoDuration,
    ).then((_) => logoShown = true);

    if (!await _signedIn()) {
      await logo;
      if (!mounted) return;
      unawaited(
        Navigator.pushReplacement(context, _route(const SplashScreen())),
      );
      return;
    }
    if (!mounted) return;

    final resume = await _jobToResume();
    // A job in progress opens straight away; otherwise the logo finishes.
    if (resume == null && !logoShown) await logo;
    // The session may have expired while looking: login takes over then.
    if (!mounted || !await _signedIn() || !mounted) return;

    final navigator = Navigator.of(context);
    final home = widget.home ?? (_) => const DriverShellScreen();
    final homeRoute = _route(Builder(builder: home), instant: resume != null);
    final logoRoute = ModalRoute.of(context);
    // Something is already open over the logo, e.g. the request whose
    // notification started the app: Home goes underneath and it stays. (A job
    // to resume then opens from Home.)
    if (logoRoute != null && !logoRoute.isCurrent) {
      navigator.replace(oldRoute: logoRoute, newRoute: homeRoute);
      return;
    }
    unawaited(navigator.pushReplacement(homeRoute));
    // Pushed in the same frame, so Home is never seen first. It stays below
    // for when the job is finished.
    if (resume != null) {
      unawaited(navigator.push(_route(resume, instant: true)));
    }
  }

  Future<bool> _signedIn() async =>
      (await AppPreferences.getAccessToken())?.isNotEmpty == true;

  Future<Widget?> _jobToResume() async {
    try {
      return await screenToResume(
        context.read<TripProvider>(),
      ).timeout(StartingScreen.resumeTimeout);
    } catch (error) {
      debugPrint('[Startup] Unable to resume a job: $error');
      return null;
    }
  }

  Route<void> _route(Widget screen, {bool instant = false}) => instant
      ? PageRouteBuilder<void>(
          pageBuilder: (_, _, _) => screen,
          transitionDuration: Duration.zero,
          reverseTransitionDuration: Duration.zero,
        )
      : MaterialPageRoute<void>(builder: (_) => screen);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: colorSurface, // Matches your onboarding style
      body: Center(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(25, 32, 25, 32),
          // DA-11: the MoveZo Partner brand mark, as on splash and sign-in.
          child: const MovezoLogo(partner: true),
        ),
      ),
    );
  }
}
