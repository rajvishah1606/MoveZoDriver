// Device preview of the request-closed popups (Figma DA-15), for checking the art and copy on a real phone when Live
// sends no offer. Not part of the app: build it with
//   flutter build apk --debug -t tool/preview_request_closed.dart
// and reinstall the normal APK afterwards. It makes no network calls.
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:movezodriver/screens/driver/widgets/request_closed_overlay.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();
  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('hi'), Locale('gu')],
      path: 'assets/translations',
      fallbackLocale: const Locale('en'),
      startLocale: const Locale('en'),
      useOnlyLangCode: true,
      child: const _Preview(),
    ),
  );
}

class _Preview extends StatelessWidget {
  const _Preview();

  @override
  Widget build(BuildContext context) => MaterialApp(
    locale: context.locale,
    supportedLocales: context.supportedLocales,
    localizationsDelegates: context.localizationDelegates,
    home: Builder(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('Request-closed preview')),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            for (final kind in RequestClosedKind.values)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: FilledButton(
                  onPressed: () =>
                      RequestClosedOverlay.show(Navigator.of(context), kind),
                  child: Text('Show ${kind.name}'),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
