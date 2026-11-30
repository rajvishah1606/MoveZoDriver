import 'dart:convert';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdfx/pdfx.dart';

import '../../../core/constants/color_constant.dart';
import '../../../core/constants/common_font.dart';
import '../../../core/services/surepass_kyc_service.dart';
import '../../../core/widgets/app_localized_text.dart';
import 'package:movezodriver/core/widgets/app_icon.dart';
import 'package:movezodriver/core/constants/common_images.dart';

/// The KYC documents stored on the server (GET /users/me/kyc/documents),
/// each drawn as an ID card: the DigiLocker Aadhaar with its photo and
/// details, PAN and licence with their PDF's first page. Read-only; files
/// stay in memory and are never saved to the phone.
class KycStoredDocuments extends StatefulWidget {
  const KycStoredDocuments({
    super.key,
    this.documents,
    this.service,
    this.details = const {},
    this.spacing = 15,
    this.pending = const {},
  });

  /// Types still with an admin: their card says Pending, not Verified.
  final Set<String> pending;

  /// The documents to show; when null they are loaded here.
  final List<KycStoredDocument>? documents;
  final SurepassKycService? service;

  /// Card details the document itself can't give, by type, as
  /// (translation key, value): e.g. the licence number and expiry, which
  /// come from the saved KYC since the PDF is only a picture.
  final Map<String, List<(String, String)>> details;

  /// Gap after each document.
  final double spacing;

  @override
  State<KycStoredDocuments> createState() => _KycStoredDocumentsState();
}

class _KycStoredDocumentsState extends State<KycStoredDocuments> {
  late final SurepassKycService _service =
      widget.service ?? SurepassKycService();
  List<KycStoredDocument> _loaded = const [];

  @override
  void initState() {
    super.initState();
    if (widget.documents != null) return;
    _service
        .documents()
        .then((documents) {
          if (!mounted) return;
          setState(() {
            _loaded = [
              for (final type in KycStoredDocument.types)
                if (documents[type] case final document?
                    when document.available)
                  document,
            ];
          });
        })
        // No list means nothing to show; the rest of KYC still shows.
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final document in widget.documents ?? _loaded) ...[
        // Keyed by URL so a rebuild keeps the downloaded preview.
        _StoredDocumentCard(
          key: ValueKey(document.url),
          document: document,
          service: _service,
          details: widget.details[document.type] ?? const [],
          pending: widget.pending.contains(document.type),
        ),
        SizedBox(height: widget.spacing),
      ],
    ],
  );
}

class _StoredDocumentCard extends StatefulWidget {
  const _StoredDocumentCard({
    super.key,
    required this.document,
    required this.service,
    this.details = const [],
    this.pending = false,
  });
  final KycStoredDocument document;
  final SurepassKycService service;
  final List<(String, String)> details;
  final bool pending;

  @override
  State<_StoredDocumentCard> createState() => _StoredDocumentCardState();
}

class _StoredDocumentCardState extends State<_StoredDocumentCard> {
  late Future<_DocumentPreview> _preview = _load();

  /// Errors show in the card with Retry; [Future.ignore] stops one that
  /// lands after this card is gone from being reported as unhandled.
  Future<_DocumentPreview> _load() {
    final preview = widget.service
        .downloadDocument(widget.document)
        .then(_DocumentPreview.decode);
    return preview..ignore();
  }

  String get _type => widget.document.type;

  void _open(Uint8List image) => showDialog<void>(
    context: context,
    builder: (dialogContext) => Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          InteractiveViewer(
            maxScale: 5,
            child: Image.memory(image, fit: BoxFit.contain),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton.filledTonal(
              onPressed: () => Navigator.pop(dialogContext),
              icon: const Icon(Icons.close_rounded),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => _KycCardShell(
    type: _type,
    verified: !widget.pending,
    pending: widget.pending,
    child: FutureBuilder<_DocumentPreview>(
      future: _preview,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Padding(
            padding: const EdgeInsets.all(14),
            child: _Message(
              icon: Icons.broken_image_outlined,
              // Names this card's document, e.g. "Couldn't load your
              // Aadhaar card."
              text: switch (_type) {
                'aadhaar' => 'kyc_aadhaar_load_error',
                'pan' => 'kyc_pan_load_error',
                _ => 'kyc_licence_load_error',
              }.tr(),
              onRetry: () => setState(() => _preview = _load()),
            ),
          );
        }
        final preview = snapshot.data;
        if (preview == null) {
          return const SizedBox(
            height: 132,
            child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
          );
        }
        return _body(preview);
      },
    ),
  );

  Widget _body(_DocumentPreview preview) {
    // The Aadhaar number goes in the card's footer, like on the card.
    final number = preview.details
        .where((detail) => detail.$1 == 'aadhaar_number')
        .map((detail) => detail.$2)
        .firstOrNull;
    final details = [
      ...preview.details.where((detail) => detail.$1 != 'aadhaar_number'),
      ...widget.details.where((detail) => detail.$2.trim().isNotEmpty),
    ];
    final isPdfPage = preview.details.isEmpty;
    final image = preview.image;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _photo(image, isPdfPage),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (index, (label, value)) in details.indexed) ...[
                      if (index > 0) const SizedBox(height: 6),
                      AppLocalizedText(
                        label.tr(),
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular,
                          height: 1.2,
                          color: colorRegularSubText,
                        ),
                      ),
                      const SizedBox(height: 1),
                      AppLocalizedText(
                        value,
                        // Card data, not UI copy.
                        translate: false,
                        maxLines: label == 'kyc_doc_address' ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: Fonts.sizeRegular + 1,
                          height: 1.25,
                          fontWeight: FontWeight.w700,
                          color: colorregulartext,
                        ),
                      ),
                    ],
                    // PDF cards: the link sits with the details, no footer.
                    if (isPdfPage && image != null) ...[
                      if (details.isNotEmpty) const SizedBox(height: 8),
                      InkWell(
                        onTap: () => _open(image),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppLocalizedText(
                              // "View Aadhaar Card" / "View PAN card" /
                              // "View licence", for this card's document.
                              switch (_type) {
                                'aadhaar' => 'kyc_card_view_aadhaar',
                                'pan' => 'kyc_card_view_pan',
                                _ => 'kyc_card_view_licence',
                              }.tr(),
                              style: TextStyle(
                                fontSize: Fonts.sizeBold,
                                fontWeight: FontWeight.w600,
                                color: colorsecondary,
                              ),
                            ),
                            AppIcon(
                              CommonImages.Arrow_right,
                              size: 18,
                              color: colorsecondary,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (number != null) ...[
          Divider(height: 1, color: colorborder.withValues(alpha: 0.5)),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: AppLocalizedText(
              number,
              translate: false,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                letterSpacing: 2.5,
                color: colorregulartext,
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// The holder's photo, or the document (margins trimmed) as a thumbnail.
  Widget _photo(Uint8List? image, bool isPdfPage) => GestureDetector(
    onTap: image == null ? null : () => _open(image),
    child: Container(
      width: isPdfPage ? 96 : 68,
      height: isPdfPage ? 64 : 84,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: themed(0xFFF2F2F2),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colorborder.withValues(alpha: 0.6)),
      ),
      child: image == null
          ? AppIcon(CommonImages.nav_user, size: 32, color: colorDarkGrey)
          : Image.memory(
              image,
              fit: BoxFit.cover,
              alignment: isPdfPage ? Alignment.topCenter : Alignment.center,
            ),
    ),
  );
}

/// A PAN with only its last four characters: "••••••234F".
String maskPan(String value) {
  final pan = value.trim().toUpperCase();
  return pan.length < 4 ? '' : '••••••${pan.substring(pan.length - 4)}';
}

/// Card details with nothing that identifies the holder in full: the PAN is
/// masked (the Aadhaar number already is).
List<(String, String)> maskedKycDetails(List<(String, String)> details) => [
  for (final (label, value) in details)
    (label, label == 'pan_number' ? maskPan(value) : value),
];

/// KYC details in the ID-card design: header, state and details. This is how
/// the app shows a verified document: ID images are never shown again after
/// upload.
class KycDetailsCard extends StatelessWidget {
  const KycDetailsCard({
    super.key,
    required this.type,
    required this.details,
    this.verified,
    this.pending = false,
  });

  /// With an admin: a Pending badge.
  final bool pending;

  /// 'aadhaar', 'pan', 'drivingLicence' or 'nextOfKin'.
  final String type;

  /// (translation key, value) pairs.
  final List<(String, String)> details;

  /// Verified / Not verified badge; null for none (e.g. next of kin).
  final bool? verified;

  @override
  Widget build(BuildContext context) => _KycCardShell(
    type: type,
    verified: pending ? false : verified,
    pending: pending,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: _KycCardShell.style(type).$3.first.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _KycCardShell.style(type).$2,
              color: _KycCardShell.style(type).$3.first,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (index, (label, value)) in details.indexed) ...[
                  if (index > 0) const SizedBox(height: 6),
                  AppLocalizedText(
                    label.tr(),
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular,
                      height: 1.2,
                      color: colorRegularSubText,
                    ),
                  ),
                  const SizedBox(height: 1),
                  AppLocalizedText(
                    value.trim().isEmpty ? '—' : value,
                    // Card data, not UI copy.
                    translate: false,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: Fonts.sizeRegular + 1,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                      color: colorregulartext,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// The ID card's frame: rounded with a shadow, and a coloured header with
/// the document's name and a Verified / Not verified badge.
class _KycCardShell extends StatelessWidget {
  const _KycCardShell({
    required this.type,
    required this.verified,
    required this.child,
    this.pending = false,
  });
  final String type;

  /// Waiting for an admin: "Pending" instead of "Not verified".
  final bool pending;

  /// Verified / Not verified badge; null for none.
  final bool? verified;
  final Widget child;

  /// Title key, icon and header colours for each kind of card.
  static (String, IconData, List<Color>) style(String type) => switch (type) {
    'aadhaar' => (
      'aadhaar',
      Icons.fingerprint_rounded,
      [themed(0xFFE8710A), themed(0xFFF7A440)],
    ),
    'pan' => (
      'pan',
      Icons.credit_card_rounded,
      [themed(0xFF0F766E), themed(0xFF14A39A)],
    ),
    'nextOfKin' => (
      'kyc_next_of_kin',
      Icons.family_restroom_rounded,
      [themed(0xFF5B21B6), themed(0xFF8B5CF6)],
    ),
    _ => (
      'driving_licence',
      Icons.badge_outlined,
      [colorPrimary, colorsecondary],
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (title, icon, colors) = style(type);
    final badgeColor = verified == true ? colorGreen : Colors.orange.shade800;
    return Container(
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colorSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorborder.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: colors,
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: AppLocalizedText(
                    title.tr().toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: Fonts.sizeBold,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                if (verified != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          verified!
                              ? Icons.verified_rounded
                              : pending
                              ? Icons.hourglass_top_rounded
                              : Icons.schedule_rounded,
                          size: 13,
                          color: badgeColor,
                        ),
                        const SizedBox(width: 3),
                        AppLocalizedText(
                          (verified!
                                  ? 'kyc_verified_tag'
                                  : pending
                                  ? 'kyc_pending_tag'
                                  : 'kyc_not_verified')
                              .tr(),
                          style: TextStyle(
                            color: badgeColor,
                            fontSize: Fonts.sizeRegular,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.onRetry});
  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
    decoration: BoxDecoration(
      color: themed(0xFFF2F2F2),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      children: [
        Icon(icon, size: 28, color: colorDarkGrey),
        const SizedBox(height: 6),
        AppLocalizedText(
          text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: Fonts.sizeRegular,
            color: colorRegularSubText,
          ),
        ),
        if (onRetry != null)
          TextButton(onPressed: onRetry, child: AppLocalizedText('retry'.tr())),
      ],
    ),
  );
}

/// What a downloaded document shows: a picture and, for Aadhaar, details.
class _DocumentPreview {
  const _DocumentPreview({this.image, this.details = const []});
  final Uint8List? image;

  /// (translation key, value) pairs.
  final List<(String, String)> details;

  /// Picks the format from the file's first bytes, not its declared type.
  static Future<_DocumentPreview> decode(Uint8List bytes) async {
    if (_startsWith(bytes, const [0x25, 0x50, 0x44, 0x46])) {
      return _DocumentPreview(image: await _renderPdf(bytes)); // %PDF
    }
    if (_startsWith(bytes, const [0xFF, 0xD8]) ||
        _startsWith(bytes, const [0x89, 0x50, 0x4E, 0x47])) {
      return _DocumentPreview(image: bytes); // JPEG / PNG
    }
    final text = utf8.decode(bytes, allowMalformed: true).trimLeft();
    if (text.startsWith('<')) return _aadhaarXml(text);
    throw const FormatException('Unsupported document');
  }

  static bool _startsWith(Uint8List bytes, List<int> prefix) =>
      bytes.length >= prefix.length &&
      List.generate(
        prefix.length,
        (i) => bytes[i] == prefix[i],
      ).every((b) => b);

  /// The first page as a PNG, at twice its size for a sharp full-width view.
  static Future<Uint8List> _renderPdf(Uint8List bytes) async {
    final PdfDocument document;
    try {
      document = await PdfDocument.openData(bytes);
    } on PlatformException catch (error) {
      // "channel-error": the app was hot restarted after adding pdfx, so
      // its native code isn't loaded; a full rebuild fixes it.
      throw FormatException('PDF renderer unavailable: ${error.code}');
    }
    try {
      final page = await document.getPage(1);
      try {
        final image = await page.render(
          width: page.width * 2,
          height: page.height * 2,
          format: PdfPageImageFormat.png,
          backgroundColor: '#FFFFFF',
        );
        if (image == null) throw const FormatException('Empty PDF page');
        return await trimDocumentMargins(image.bytes);
      } finally {
        await page.close();
      }
    } finally {
      await document.close();
    }
  }

  /// DigiLocker / offline e-KYC XML: `<UidData uid="..">` holding
  /// `<Poi name dob gender/>`, `<Poa .../>` and `<Pht>base64 JPEG</Pht>`.
  static _DocumentPreview _aadhaarXml(String xml) {
    String? attribute(String tag, String name) => RegExp(
      '<$tag\\b[^>]*\\b$name="([^"]*)"',
    ).firstMatch(xml)?.group(1)?.trim();

    Uint8List? photo;
    final encoded = RegExp(
      r'<Pht>\s*([A-Za-z0-9+/=\s]+?)\s*</Pht>',
    ).firstMatch(xml)?.group(1);
    if (encoded != null) {
      try {
        photo = base64Decode(encoded.replaceAll(RegExp(r'\s'), ''));
      } on FormatException {
        photo = null;
      }
    }

    final uid = attribute('UidData', 'uid') ?? '';
    final digits = uid.replaceAll(RegExp(r'\D'), '');
    final gender = switch (attribute('Poi', 'gender')?.toUpperCase()) {
      'M' => 'Male',
      'F' => 'Female',
      'T' => 'Transgender',
      final other => other,
    };
    final address = [
      for (final part in const [
        'house',
        'street',
        'lm',
        'loc',
        'vtc',
        'dist',
        'state',
        'pc',
      ])
        attribute('Poa', part),
    ].whereType<String>().where((part) => part.isNotEmpty).join(', ');

    final details = <(String, String)>[
      if (attribute('Poi', 'name') case final name? when name.isNotEmpty)
        ('kyc_doc_name', name),
      if (digits.length >= 4)
        ('aadhaar_number', 'XXXX XXXX ${digits.substring(digits.length - 4)}'),
      if (attribute('Poi', 'dob') case final dob? when dob.isNotEmpty)
        ('dob', dob),
      if (gender != null && gender.isNotEmpty) ('kyc_doc_gender', gender),
      if (address.isNotEmpty) ('kyc_doc_address', address),
    ];
    if (photo == null && details.isEmpty) {
      throw const FormatException('Unreadable Aadhaar XML');
    }
    return _DocumentPreview(image: photo, details: details);
  }
}

/// Crops the blank page margins around a rendered PDF page (DigiLocker
/// puts the licence on a mostly empty A4 page), keeping a small border.
/// Returns [png] unchanged if the page is blank or nothing can be cut.
Future<Uint8List> trimDocumentMargins(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return png;
    final width = image.width, height = image.height;
    bool blank(int x, int y) {
      final i = (y * width + x) * 4;
      // Near-white or transparent counts as margin.
      return data.getUint8(i + 3) < 16 ||
          (data.getUint8(i) > 242 &&
              data.getUint8(i + 1) > 242 &&
              data.getUint8(i + 2) > 242);
    }

    bool rowBlank(int y) {
      for (var x = 0; x < width; x += 2) {
        if (!blank(x, y)) return false;
      }
      return true;
    }

    bool columnBlank(int x, int top, int bottom) {
      for (var y = top; y <= bottom; y += 2) {
        if (!blank(x, y)) return false;
      }
      return true;
    }

    var top = 0, bottom = height - 1;
    while (top < bottom && rowBlank(top)) {
      top++;
    }
    while (bottom > top && rowBlank(bottom)) {
      bottom--;
    }
    var left = 0, right = width - 1;
    while (left < right && columnBlank(left, top, bottom)) {
      left++;
    }
    while (right > left && columnBlank(right, top, bottom)) {
      right--;
    }
    if (top >= bottom || left >= right) return png;
    const pad = 12;
    final crop = Rect.fromLTRB(
      (left - pad).clamp(0, width).toDouble(),
      (top - pad).clamp(0, height).toDouble(),
      (right + pad + 1).clamp(0, width).toDouble(),
      (bottom + pad + 1).clamp(0, height).toDouble(),
    );
    // Not worth re-encoding for a tiny trim.
    if (crop.width * crop.height > width * height * 0.95) return png;

    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      crop,
      Offset.zero & crop.size,
      Paint()..filterQuality = FilterQuality.none,
    );
    final cropped = await recorder.endRecording().toImage(
      crop.width.round(),
      crop.height.round(),
    );
    try {
      final bytes = await cropped.toByteData(format: ui.ImageByteFormat.png);
      return bytes == null ? png : bytes.buffer.asUint8List();
    } finally {
      cropped.dispose();
    }
  } finally {
    image.dispose();
  }
}
