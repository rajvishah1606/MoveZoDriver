/// What the Phase 1 launch offers. One place to switch a feature on when the
/// owner approves it, instead of hiding it screen by screen.
abstract final class LaunchScope {
  /// Partner withdrawals and payouts. Off in Phase 1 (decided 27–28 Nov
  /// 2026): customers pay the partner directly, the platform fee is debited
  /// from the wallet, dues are paid in the app through Razorpay, and nothing
  /// is paid out of the wallet. Withdrawals come with Phase 2.
  static const bool withdrawals = false;
}
