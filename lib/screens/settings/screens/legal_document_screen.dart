import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_app_bar.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../data/settings_api.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

/// Terms & Conditions or Privacy Policy, as published in the admin panel.
class LegalDocumentScreen extends StatefulWidget {
  const LegalDocumentScreen({
    super.key,
    required this.title,
    required this.load,
  });

  /// Translation key of the screen title.
  final String title;
  final Future<LegalDocument?> Function() load;

  @override
  State<LegalDocumentScreen> createState() => _LegalDocumentScreenState();
}

class _LegalDocumentScreenState extends State<LegalDocumentScreen> {
  late Future<LegalDocument?> _document = widget.load();

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: colorbackground,
    appBar: CommonAppBar(title: widget.title),
    body: FutureBuilder<LegalDocument?>(
      future: _document,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final document = snapshot.data;
        if (snapshot.hasError || document == null || document.body.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIcon(
                    CommonImages.Document,
                    size: 40,
                    color: colorDarkGrey,
                  ),
                  const SizedBox(height: 10),
                  AppLocalizedText(
                    (snapshot.hasError
                            ? 'settings_document_failed'
                            : 'settings_document_unpublished')
                        .tr(),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: Fonts.sizeBold,
                      color: colorRegularSubText,
                    ),
                  ),
                  if (snapshot.hasError)
                    TextButton(
                      onPressed: () =>
                          setState(() => _document = widget.load()),
                      child: AppLocalizedText('retry'.tr()),
                    ),
                ],
              ),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(25, 12, 25, 32),
          children: [
            if (document.title.isNotEmpty)
              AppLocalizedText(
                document.title,
                translate: false,
                style: TextStyle(
                  fontSize: Fonts.sizeTitle,
                  fontWeight: FontWeight.w700,
                  color: colorregulartext,
                ),
              ),
            if (document.updatedAt != null) ...[
              const SizedBox(height: 4),
              AppLocalizedText(
                'settings_document_updated'.tr(
                  args: [DateFormat('dd MMM yyyy').format(document.updatedAt!)],
                ),
                style: TextStyle(
                  fontSize: Fonts.sizeRegular,
                  color: colorRegularSubText,
                ),
              ),
            ],
            const SizedBox(height: 14),
            SelectableText(
              document.body,
              style: TextStyle(
                fontSize: Fonts.sizeBold,
                height: 1.55,
                color: colorregulartext,
              ),
            ),
          ],
        );
      },
    ),
  );
}
