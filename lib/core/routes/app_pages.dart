import 'package:flutter/material.dart';

import '../../screens/login/screens/login_screen.dart';
import '../../screens/driver/screens/driver_payment_screen.dart';
import '../../screens/driver/screens/driver_shell_screen.dart';
import '../../screens/otp/screens/otp_screen.dart';
import '../../screens/signup/screens/signup_screen.dart';
import '../../screens/signup/screens/role_intent_screen.dart';
import '../../screens/kyc/screens/bank_details_screen.dart';
import '../../screens/kyc/screens/business_details_screen.dart';
import '../../screens/kyc/screens/kyc_onboarding_screen.dart';
import '../../screens/kyc/screens/vehicle_details_screen.dart';
import '../../screens/splash/screens/splash_screen.dart';
import '../../screens/starting/screen/starting_screen.dart';
import '../../screens/profile/screens/my_profile_screen.dart';
import '../../screens/profile/screens/edit_profile_screen.dart';
import '../../screens/profile/screens/language_screen.dart';
import '../../screens/saved_addresses/screens/saved_addresses_screen.dart';
import '../../screens/team/screens/team_members_screen.dart';
import '../../screens/notifications/screens/notifications_screen.dart';

part 'app_routes.dart';

class AppPages {
  static const initialRoute = Routes.inital;

  static Map<String, WidgetBuilder> get routes => {
    Routes.inital: (_) => const StartingScreen(),
    Routes.splash: (_) => const SplashScreen(),
    Routes.login: (_) => const LoginScreen(),
    Routes.driverPayment: (_) => const DriverPaymentScreen(),
    Routes.driverHome: (_) => const DriverShellScreen(),
    Routes.driverWallet: (_) => const DriverShellScreen(initialIndex: 2),
    Routes.signup: (_) => const RoleIntentScreen(),
    Routes.signupDetails: (_) => const SignupScreen(),
    Routes.otp: (_) => const OtpScreen(),
    Routes.kycOnboarding: (_) => const KycOnboardingScreen(),
    Routes.bankDetails: (_) => const BankDetailsScreen(),
    Routes.vehicleDetails: (_) => const VehicleDetailsScreen(),
    Routes.businessDetails: (_) => const BusinessDetailsScreen(),
    Routes.onboardingBusinessDetails: (_) =>
        const BusinessDetailsScreen(isOnboarding: true),
    Routes.myProfile: (_) => const MyProfileScreen(),
    Routes.editProfile: (_) => const EditProfileScreen(),
    Routes.language: (_) => const LanguageScreen(),
    Routes.savedAddresses: (_) => const SavedAddressesScreen(),
    Routes.teamMembers: (_) => const TeamMembersScreen(),
    Routes.notifications: (_) => const NotificationsScreen(),
    // Routes.signup: (_) => const RegistrationScreen(),
    // Routes.otp: (_) => const OtpScreen(),
    Routes.dashboard: (_) => const DriverShellScreen(),
    // Routes.orders: (_) => const OrdersScreen(),
    // Routes.liveTracking: (context) => const LiveTrackingScreen(),
    // Routes.epodInvoice: (context) => const EpodInvoiceScreen(),
    // Routes.rateTrip: (context) => const RateTripScreen(),
    // Routes.pickUpLocationSave: (context) => const PickUpLoactionSave(),
    // Routes.dropLocationSave: (context) => const DropLoactionSave(),
    // Routes.officeShifting: (context) =>
    //     const OfficeShiftingCompanyDetailsScreen(),
    // Routes.homeShifting: (context) => const HomeShiftingDetailsScreen(),
  };
}
