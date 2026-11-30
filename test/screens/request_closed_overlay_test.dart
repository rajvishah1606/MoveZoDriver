import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:movezodriver/core/constants/common_images.dart';
import 'package:movezodriver/screens/driver/widgets/request_closed_overlay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Figma request-closed art is bundled at 1x, 2x and 3x', () async {
    for (final path in [
      CommonImages.jobTakenSad,
      CommonImages.timesUp,
      CommonImages.customerCancelled,
    ]) {
      final name = path.split('/').last;
      for (final variant in [
        path,
        'assets/images/2.0x/$name',
        'assets/images/3.0x/$name',
      ]) {
        final bytes = await rootBundle.load(variant);
        expect(bytes.lengthInBytes, greaterThan(1000), reason: variant);
      }
    }
  });

  for (final kind in RequestClosedKind.values) {
    testWidgets('${kind.name} card shows its illustration and closes in 2 s', (
      tester,
    ) async {
      final navigatorKey = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(navigatorKey: navigatorKey, home: const Scaffold()),
      );
      final shown = RequestClosedOverlay.show(navigatorKey.currentState!, kind);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(
        find.byKey(ValueKey('request-closed-${kind.name}')),
        findsOneWidget,
      );
      expect(
        find.byKey(ValueKey('request-closed-art-${kind.name}')),
        findsOneWidget,
      );
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      await tester.pump(RequestClosedOverlay.duration);
      await tester.pumpAndSettle();
      await shown;
      expect(find.byKey(ValueKey('request-closed-${kind.name}')), findsNothing);
    });
  }
}
