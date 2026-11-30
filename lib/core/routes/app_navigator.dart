import 'package:flutter/material.dart';

class AppNavigator {
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// Push a typed page route when the destination cannot be represented by a
  /// named route (for example, result-returning map pickers).
  static Future<T?> pushRoute<T>(BuildContext context, Route<T> route) {
    return Navigator.push<T>(context, route);
  }

  /// Replace the current page with a typed page route.
  static Future<T?> pushReplacementRoute<T, TO>(
    BuildContext context,
    Route<T> route,
  ) {
    return Navigator.pushReplacement<T, TO>(context, route);
  }

  /// Push
  static Future<T?> push<T>(
    BuildContext context,
    String route, {
    Object? arguments,
  }) {
    return Navigator.pushNamed<T>(context, route, arguments: arguments);
  }

  /// Push Replacement
  static Future<T?> pushReplacement<T, TO>(
    BuildContext context,
    String route, {
    Object? arguments,
  }) {
    return Navigator.pushReplacementNamed<T, TO>(
      context,
      route,
      arguments: arguments,
    );
  }

  /// Remove all previous screens
  static Future<T?> pushAndRemoveUntil<T>(
    BuildContext context,
    String route, {
    Object? arguments,
  }) {
    return Navigator.pushNamedAndRemoveUntil<T>(
      context,
      route,
      (route) => false,
      arguments: arguments,
    );
  }

  /// Pop
  static void pop<T>(
    BuildContext context, [
    T? result,
    bool rootNavigator = false,
  ]) {
    Navigator.of(context, rootNavigator: rootNavigator).pop(result);
  }

  /// Pop until first
  static void popToFirst(BuildContext context) {
    Navigator.popUntil(context, (route) => route.isFirst);
  }

  /// Pop until specific route
  static void popUntil(BuildContext context, String routeName) {
    Navigator.popUntil(context, ModalRoute.withName(routeName));
  }
}
