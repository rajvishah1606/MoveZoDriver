part of 'app_pages.dart';

abstract class Routes {
  static const inital = '/';
  static const splash = '/splash';
  static const login = '/login';
  static const driverPayment = '/driver/payment';
  static const driverHome = '/driver/home';
  static const driverWallet = '/driver/wallet';
  static const signup = '/signup';
  static const signupDetails = '/signup/details';
  static const otp = '/otp';
  static const kycOnboarding = '/driver/kyc';
  static const bankDetails = '/driver/kyc/bank';
  static const vehicleDetails = '/driver/kyc/vehicle';
  static const businessDetails = '/driver/kyc/business';
  static const onboardingBusinessDetails = '/driver/kyc/business/onboarding';
  static const myProfile = '/driver/profile/details';
  static const editProfile = '/driver/profile/edit';
  static const dashboard = '/dashboard';
  static const orders = '/orders';
  static const language = '/language';
  static const savedAddresses = '/driver/profile/addresses';
  static const teamMembers = '/driver/profile/team';
  static const notifications = '/driver/notifications';
  static const liveTracking = '/live-tracking';
  static const epodInvoice = '/epod-invoice';
  static const rateTrip = '/rate-trip';
  static const pickUpLocationSave = '/pickup-location-save';
  static const dropLocationSave = '/drop-location-save';
  static const officeShifting = '/office-shifting';
  static const homeShifting = '/home-shifting';
}
