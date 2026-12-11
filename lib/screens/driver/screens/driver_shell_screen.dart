import 'dart:async';

import 'package:movezodriver/core/widgets/app_localized_text.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import '../../../core/services/notification_router.dart';
import 'package:provider/provider.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import '../../../core/constants/color_constant.dart';
import 'driver_home_screen.dart';
import '../../orders/screens/driver_orders_screen.dart';
import '../../wallet/screens/my_wallet_screen.dart';
import '../provider/driver_home_provider.dart';
import '../widgets/complete_profile_gate.dart';
import '../../profile/provider/profile_provider.dart';
import '../../profile/screens/profile_screen.dart';
import 'package:movezodriver/core/constants/common_font.dart';

class DriverShellScreen extends StatefulWidget {
  const DriverShellScreen({super.key, this.initialIndex = 0});

  /// Tab shown first: 0 Home, 1 Jobs, 2 Wallet, 3 Profile.
  final int initialIndex;

  static _DriverShellScreenState? _shown;

  /// The Home tab is on screen: selected, not behind the profile gate, and
  /// no other screen pushed on top. New requests open full screen there and
  /// as a popup everywhere else.
  static bool get isHomeOnScreen {
    final state = _shown;
    if (state == null || !state.mounted) return false;
    return state._index == 0 &&
        !state._blocked &&
        (ModalRoute.of(state.context)?.isCurrent ?? false);
  }

  /// The shell is built (signed in and past the splash).
  static bool get isShown => _shown?.mounted ?? false;

  /// Switches to [index] when the shell itself is the screen on top; false
  /// when another screen is open over it (a trip in progress is never
  /// closed by a notification).
  static bool showTab(int index) {
    final state = _shown;
    if (state == null || !state.mounted) return false;
    if (!(ModalRoute.of(state.context)?.isCurrent ?? false)) return false;
    if (state._blocked) return false;
    state._select(index);
    return true;
  }

  @override
  State<DriverShellScreen> createState() => _DriverShellScreenState();
}

class _DriverShellScreenState extends State<DriverShellScreen> {
  late int _index = widget.initialIndex;
  bool _blocked = false;

  void _select(int index) => setState(() => _index = index);

  @override
  void initState() {
    super.initState();
    DriverShellScreen._shown = this;
    // Never hold the loader longer than this if the profile cannot load.
    _loaderTimeout = Timer(const Duration(seconds: 15), () {
      if (mounted) setState(() => _loaderTimedOut = true);
    });
    // A notification tapped while the app was starting is opened now.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => NotificationRouter.flush(),
    );
  }

  @override
  void dispose() {
    _loaderTimeout?.cancel();
    if (identical(DriverShellScreen._shown, this)) {
      DriverShellScreen._shown = null;
    }
    super.dispose();
  }

  /// The driver tapped Next on Complete Your Profile (all verified).
  bool _profileGatePassed = false;

  Timer? _loaderTimeout;
  bool _loaderTimedOut = false;

  @override
  Widget build(BuildContext context) {
    final systemBottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final pages = [
      DriverHomeScreen(
        isActive: _index == 0,
        onSeeAllOrders: () => setState(() => _index = 1),
      ),
      const DriverOrdersScreen(),
      // DA-05: the driver's real wallet, not the sample payment design.
      const MyWalletScreen(showBackButton: false),
      const ProfileScreen(),
    ];
    // DA-12: incomplete or unapproved KYC blocks every tab. The tabs stay
    // mounted underneath (Home keeps the profile and eligibility loaded) but
    // cannot be reached; only the KYC, vehicle and bank flows open.
    final profile = context.watch<ProfileProvider?>();
    final home = context.watch<DriverHomeProvider?>();
    // Next on the gate (all verified) lets the driver through; it shows
    // again if a document later stops being verified.
    if (_profileGatePassed &&
        profile != null &&
        ((CompleteProfileGate.stepsOf(profile) != null &&
                !CompleteProfileGate.allVerified(profile)) ||
            (profile.kycLoaded && !profile.isKycComplete))) {
      _profileGatePassed = false;
    }
    final blocked = _blocked =
        !_profileGatePassed &&
        profile != null &&
        home != null &&
        CompleteProfileGate.isBlocking(profile, home);
    // Until the profile has loaded nobody knows whether it is complete: show a
    // loader instead of Home, so an incomplete profile goes straight to
    // Complete Your Profile without Home flashing first.
    final checking =
        !blocked &&
        !_loaderTimedOut &&
        !_profileGatePassed &&
        profile != null &&
        !profile.loadAttempted;
    _blocked = blocked || checking;
    return Scaffold(
      body: Stack(
        children: [
          IndexedStack(index: _index, children: pages),
          if (checking)
            Positioned.fill(
              child: ColoredBox(
                color: colorbackground,
                child: const Center(child: CircularProgressIndicator()),
              ),
            ),
          if (blocked)
            Positioned.fill(
              child: CompleteProfileGate(
                onNext: () => setState(() {
                  _profileGatePassed = true;
                  _index = 0;
                }),
              ),
            ),
        ],
      ),
      bottomNavigationBar: blocked || checking
          ? null
          : Container(
              height: 66 + systemBottomInset,
              padding: EdgeInsets.fromLTRB(25, 7, 25, 7 + systemBottomInset),
              decoration: BoxDecoration(
                color: colorSurface,
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x14000000),
                    blurRadius: 18,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  _navItem(0, CommonImages.Home, context.tr('home')),
                  _navItem(1, CommonImages.Box, context.tr('jobs')),
                  _navItem(
                    2,
                    CommonImages.Headphones_Square,
                    context.tr('wallet'),
                  ),
                  _navItem(3, CommonImages.User, context.tr('profile')),
                ],
              ),
            ),
    );
  }

  Widget _navItem(
    int index,
    String icon,
    //IconData selectedIcon,
    String label,
  ) {
    final selected = _index == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _index = index),
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 48,
          decoration: BoxDecoration(
            color: selected ? colorsecondary : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: selected
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Image.asset(icon, height: 17, width: 18, color: colorWhite),
                    const SizedBox(width: 6),
                    AppLocalizedText(
                      label,
                      style: TextStyle(
                        color: colorWhite,
                        fontSize: Fonts.sizeBold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                )
              : Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Image.asset(
                    icon,
                    height: 17,
                    width: 18,
                    // Lighter on dark so inactive tabs still read.
                    color: AppPalette.isDark
                        ? const Color(0xFFB5B8BF)
                        : const Color(0xFF777777),
                  ),
                ),
        ),
      ),
    );
  }
}
