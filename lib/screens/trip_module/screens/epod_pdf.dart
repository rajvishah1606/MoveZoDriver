import 'dart:typed_data';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/api_endpoints.dart';
import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/constants/common_images.dart';
import '../../../core/services/api_service.dart';
import '../../../core/widgets/app_icon.dart';
import '../../../core/widgets/app_localized_text.dart';
import '../widgets/trip_components.dart';

typedef EpodPdfDownload = Future<Uint8List> Function(String tripId);
typedef EpodPdfShare =
    Future<void> Function(Uint8List bytes, String fileName, Rect? origin);

/// GET /trips/{id}/epod/pdf: the trip's invoice / proof of delivery. Throws
/// when the reply is not a PDF.
Future<Uint8List> downloadEpodPdf(String tripId) async {
  final bytes = await ApiService().getPrivateDocument(
    ApiEndpoints.tripEpodPdf(tripId),
    accept: 'application/pdf',
    maxBytes: 10 * 1024 * 1024,
  );
  // Every PDF starts with "%PDF".
  if (bytes.length < 4 || String.fromCharCodes(bytes.take(4)) != '%PDF') {
    throw const FormatException('Not a PDF');
  }
  return bytes;
}

/// The phone's share sheet with the PDF attached.
Future<void> shareEpodPdf(
  Uint8List bytes,
  String fileName,
  Rect? origin,
) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'application/pdf')],
      fileNameOverrides: [fileName],
      // Where the share sheet points from on iPad.
      sharePositionOrigin: origin,
    ),
  );
}

/// "ePOD-ORD-126.pdf".
String epodFileName(String reference) {
  final safe = reference.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
  return 'ePOD${safe.isEmpty ? '' : '-$safe'}.pdf';
}

Rect? _originOf(BuildContext context) {
  final box = context.findRenderObject();
  return box is RenderBox && box.hasSize
      ? box.localToGlobal(Offset.zero) & box.size
      : null;
}

/// "View" or "Share" for the trip's invoice / ePOD.
Future<void> showEpodPdfSheet(
  BuildContext context, {
  required String tripId,
  required String reference,
  EpodPdfDownload download = downloadEpodPdf,
  EpodPdfShare share = shareEpodPdf,
}) async {
  final navigator = Navigator.of(context);
  final origin = _originOf(context);
  final picked = await showModalBottomSheet<({bool view, Uint8List bytes})>(
    context: context,
    backgroundColor: colorSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => _EpodPdfSheet(tripId: tripId, download: download),
  );
  if (picked == null) return;
  final fileName = epodFileName(reference);
  if (picked.view) {
    await navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => EpodPdfScreen(
          bytes: picked.bytes,
          fileName: fileName,
          share: share,
        ),
      ),
    );
  } else {
    await share(picked.bytes, fileName, origin);
  }
}

/// Downloads the PDF for the chosen action, then closes with it.
class _EpodPdfSheet extends StatefulWidget {
  const _EpodPdfSheet({required this.tripId, required this.download});

  final String tripId;
  final EpodPdfDownload download;

  @override
  State<_EpodPdfSheet> createState() => _EpodPdfSheetState();
}

class _EpodPdfSheetState extends State<_EpodPdfSheet> {
  /// The action being downloaded for: true to view, false to share.
  bool? _busy;
  bool _failed = false;

  Future<void> _pick(bool view) async {
    if (_busy != null) return;
    setState(() {
      _busy = view;
      _failed = false;
    });
    try {
      final bytes = await widget.download(widget.tripId);
      if (mounted) Navigator.pop(context, (view: view, bytes: bytes));
    } catch (error) {
      debugPrint('[ePOD] PDF download failed: $error');
      if (!mounted) return;
      setState(() {
        _busy = null;
        _failed = true;
      });
    }
  }

  Widget _action(String image, String label, bool view) => ListTile(
    key: ValueKey(view ? 'epod-pdf-view' : 'epod-pdf-share'),
    contentPadding: EdgeInsets.zero,
    leading: AppIcon(image, size: 22, color: colorsecondary),
    title: AppLocalizedText(
      label.tr(),
      translate: false,
      style: TextStyle(
        fontFamily: Fonts.satoshiBold,
        fontSize: Fonts.sizeBold,
        fontWeight: FontWeight.w700,
        color: colorregulartext,
      ),
    ),
    trailing: _busy == view
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const AppIcon(CommonImages.Arrow_right, size: 16),
    onTap: _busy == null ? () => _pick(view) : null,
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(25, 16, 25, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _action(CommonImages.Document, 'epod_pdf_view', true),
          Divider(height: 1, color: themed(0xFFECECEC)),
          _action(CommonImages.share, 'epod_pdf_share', false),
          if (_failed) ...[
            const SizedBox(height: 8),
            AppLocalizedText(
              'epod_pdf_failed'.tr(),
              translate: false,
              textAlign: TextAlign.center,
              style: TextStyle(color: error, fontSize: Fonts.sizeRegular),
            ),
          ],
        ],
      ),
    ),
  );
}

/// The downloaded PDF, with a Share button.
class EpodPdfScreen extends StatefulWidget {
  const EpodPdfScreen({
    super.key,
    required this.bytes,
    required this.fileName,
    this.share = shareEpodPdf,
  });

  final Uint8List bytes;
  final String fileName;
  final EpodPdfShare share;

  @override
  State<EpodPdfScreen> createState() => _EpodPdfScreenState();
}

class _EpodPdfScreenState extends State<EpodPdfScreen> {
  late final PdfControllerPinch _controller = PdfControllerPinch(
    // A copy: the renderer may take over the bytes it is given.
    document: PdfDocument.openData(Uint8List.fromList(widget.bytes)),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: colorbackground,
    bottomNavigationBar: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(25, 8, 25, 16),
        child: Builder(
          builder: (context) => TripPrimaryButton(
            label: 'epod_pdf_share'.tr(),
            onPressed: () =>
                widget.share(widget.bytes, widget.fileName, _originOf(context)),
          ),
        ),
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(25, 4, 25, 8),
            child: TripPageHeader(
              title: 'Invoice / ePOD',
              subtitle: widget.fileName,
            ),
          ),
          Expanded(
            child: PdfViewPinch(
              controller: _controller,
              builders: PdfViewPinchBuilders<DefaultBuilderOptions>(
                options: const DefaultBuilderOptions(),
                documentLoaderBuilder: (_) =>
                    const Center(child: CircularProgressIndicator()),
                errorBuilder: (_, _) => Center(
                  child: AppLocalizedText(
                    'epod_pdf_failed'.tr(),
                    translate: false,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
