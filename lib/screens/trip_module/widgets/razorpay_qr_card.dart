import 'package:flutter/material.dart';
import 'package:movezodriver/core/widgets/app_localized_text.dart';

/// Shows only the "BHIM / UPI — QR — SCAN & PAY WITH ANY UPI APP" card from
/// a Razorpay QR image.
///
/// Razorpay's `imageUrl` serves a tall poster (674x1644: Razorpay logo, the
/// QR card, UPI app logos, merchant name). For such a poster this crops to
/// the card; any other image (e.g. a plain square QR) is shown whole.
class RazorpayQrCard extends StatefulWidget {
  const RazorpayQrCard({super.key, required this.image, this.maxWidth = 300});

  final ImageProvider image;
  final double maxWidth;

  /// The QR card inside Razorpay's poster, as fractions of the image size
  /// (measured on the 674x1644 poster, inset past the card's border).
  static const posterCardCrop = Rect.fromLTWH(
    112 / 674,
    526 / 1644,
    450 / 674,
    600 / 1644,
  );

  /// Height/width above which the image is treated as the poster.
  static const _posterMinAspect = 1.8;

  @override
  State<RazorpayQrCard> createState() => _RazorpayQrCardState();
}

class _RazorpayQrCardState extends State<RazorpayQrCard> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  ImageInfo? _info;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  @override
  void didUpdateWidget(RazorpayQrCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image) _resolve();
  }

  void _resolve() {
    final stream = widget.image.resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key && !_failed) return;
    _detach();
    _failed = false;
    _listener = ImageStreamListener(
      (info, _) {
        if (!mounted) return info.dispose();
        setState(() {
          _info?.dispose();
          _info = info;
        });
      },
      onError: (_, _) {
        if (mounted) setState(() => _failed = true);
      },
    );
    _stream = stream..addListener(_listener!);
  }

  void _detach() {
    final listener = _listener;
    if (listener != null) _stream?.removeListener(listener);
    _stream = null;
    _listener = null;
  }

  void _retry() {
    widget.image.evict();
    setState(() {
      _info?.dispose();
      _info = null;
      _failed = true; // forces _resolve to re-attach
    });
    _resolve();
  }

  @override
  void dispose() {
    _detach();
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    Widget child;
    double aspect;
    if (_failed && info == null) {
      aspect = 1;
      child = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLocalizedText(
              'QR image could not be loaded.',
              textAlign: TextAlign.center,
            ),
            TextButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh),
              label: const AppLocalizedText('Retry'),
            ),
          ],
        ),
      );
    } else if (info == null) {
      aspect = 0.75;
      child = const Center(child: CircularProgressIndicator());
    } else {
      final w = info.image.width.toDouble();
      final h = info.image.height.toDouble();
      final crop = h / w >= RazorpayQrCard._posterMinAspect
          ? RazorpayQrCard.posterCardCrop
          : const Rect.fromLTWH(0, 0, 1, 1);
      aspect = (crop.width * w) / (crop.height * h);
      child = LayoutBuilder(
        builder: (context, box) {
          final fullW = box.maxWidth / crop.width;
          final fullH = fullW * h / w;
          return Stack(
            clipBehavior: Clip.hardEdge,
            children: [
              Positioned(
                left: -crop.left * fullW,
                top: -crop.top * fullH,
                width: fullW,
                height: fullH,
                child: RawImage(
                  image: info.image,
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                ),
              ),
            ],
          );
        },
      );
    }
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: widget.maxWidth),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0xFFF7F7F7),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE4E7EB)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: AspectRatio(aspectRatio: aspect, child: child),
        ),
      ),
    );
  }
}
